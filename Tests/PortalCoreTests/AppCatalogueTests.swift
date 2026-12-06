import XCTest
import QuantumStore
@testable import PortalCore

final class AppCatalogueTests: XCTestCase {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func realBytes() throws -> Data { try Data(contentsOf: Self.repoRoot.appendingPathComponent("releases/apps.json")) }

    func canonical(_ mutate: (inout AppsCatalogue) -> Void) throws -> Data {
        var c = try AppsCatalogue.decodeCanonical(try realBytes())
        mutate(&c)
        return try c.canonicalData
    }

    func release(url: String) -> AppRelease {
        AppRelease(version: "1.0.0", channel: "stable", minMacOS: "14.0",
                   asset: AppAsset(url: url, sha256: String(repeating: "a", count: 64), bytes: 10))
    }

    func testRealAppsJSONDecodesAndValidates() throws {
        let c = try AppsCatalogue.decodeCanonical(try realBytes())
        XCTAssertEqual(c.schema, "quantum-apps/1")
        XCTAssertEqual(c.apps.map(\.appId), ["qis", "qvu", "qiu", "qfm", "qmc", "qme"])
        XCTAssertEqual(c.apps.first { $0.appId == "qme" }?.requirements.count, 0)
    }

    func testBundledCopyIsByteIdenticalToReleasesFile() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "apps", withExtension: "json")
            ?? Bundle(for: Self.self).url(forResource: "apps", withExtension: "json"))
        _ = url
        let bundled = try AppsCatalogue.bundled()
        XCTAssertEqual(bundled, try AppsCatalogue.decodeCanonical(try realBytes()))
        let resource = Self.repoRoot.appendingPathComponent("Sources/PortalCore/Resources/apps.json")
        XCTAssertEqual(try Data(contentsOf: resource), try realBytes(), "run `make sync`")
    }

    func testNonCanonicalBytesRefused() throws {
        let pretty = try JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: realBytes()),
                                                options: [.prettyPrinted])
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(pretty)) { XCTAssertEqual($0 as? AppsError, .notCanonical) }
        var trailing = try realBytes(); trailing.append(0x0A)
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(trailing)) { XCTAssertEqual($0 as? AppsError, .notCanonical) }
    }

    func testDuplicateAppIdRefused() throws {
        let data = try canonical { $0.apps[1].appId = $0.apps[0].appId }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data)) { XCTAssertEqual($0 as? AppsError, .duplicateAppId("qis")) }
    }

    func testDuplicateBundleIdRefused() throws {
        let data = try canonical { $0.apps[1].bundleId = $0.apps[0].bundleId }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data)) {
            XCTAssertEqual($0 as? AppsError, .duplicateBundleId("com.exalandru.qis"))
        }
    }

    func testInvalidAppIdAndRequirementRefused() throws {
        let badId = try canonical { $0.apps[0].appId = "QIS" }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(badId)) { XCTAssertEqual($0 as? AppsError, .invalidAppId("QIS")) }
        let badRelease = try canonical { $0.apps[0].requirements[0].minRelease = 0 }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(badRelease))
        let badModel = try canonical { $0.apps[0].requirements[0].modelId = "Bad Id" }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(badModel))
    }

    func testAssetHostRule() throws {
        let good = "https://github.com/exalandru/quantum-releases/releases/download/qis-1.0.0/Q.zip"
        let ok = try canonical { $0.apps[0].release = release(url: good) }
        XCTAssertNotNil(try AppsCatalogue.decodeCanonical(ok).apps[0].release)
        let bad = [
            "https://evil.example.com/exalandru/quantum-releases/releases/download/x.zip",
            "https://github.com/other/quantum-releases/releases/download/x.zip",
            "http://github.com/exalandru/quantum-releases/releases/download/x.zip",
            "https://github.com.evil.com/exalandru/quantum-releases/releases/download/x.zip",
            "https://github.com@evil.com/exalandru/quantum-releases/releases/download/x.zip",
            "https://github.com/exalandru/quantum-releases/releases/download/",
        ]
        for url in bad {
            let data = try canonical { $0.apps[0].release = release(url: url) }
            XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data), url) {
                guard case .assetHostNotAllowed = $0 as? AppsError else { return XCTFail("\(url): \($0)") }
            }
        }
    }

    func testUnknownSchemaRefused() throws {
        let data = try canonical { $0.schema = "quantum-apps/2" }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data)) {
            XCTAssertEqual($0 as? AppsError, .unsupportedSchema("quantum-apps/2"))
        }
    }
}
