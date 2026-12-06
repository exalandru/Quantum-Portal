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

    func testGithubRepoRules() throws {
        let c = try AppsCatalogue.decodeCanonical(try realBytes())
        XCTAssertEqual(c.apps.map(\.githubRepo), ["Quantum-Image-Studio", "Quantum-Video-Upscaler", "Quantum-Image-Upscaler",
                                                  "Quantum-Film-Maker", "Quantum-Music-Composer", "Quantum-Media-Encoder"])
        for bad in ["", "a/b", "..", ".", "evil repo", "a?b", "exalandru/x", "x\u{00E9}"] {
            let data = try canonical { $0.apps[0].githubRepo = bad }
            XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data), bad) {
                XCTAssertEqual($0 as? AppsError, .invalidGithubRepo(appId: "qis", repo: bad))
            }
        }
        let dup = try canonical { $0.apps[1].githubRepo = $0.apps[0].githubRepo }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(dup)) {
            XCTAssertEqual($0 as? AppsError, .duplicateGithubRepo("Quantum-Image-Studio"))
        }
        XCTAssertEqual(AppsCatalogue.githubOwner, "exalandru")
        XCTAssertNil(AppsCatalogue.requiredTeamID)
    }

    func testUnknownSchemaRefused() throws {
        let data = try canonical { $0.schema = "quantum-apps/2" }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data)) {
            XCTAssertEqual($0 as? AppsError, .unsupportedSchema("quantum-apps/2"))
        }
    }
}
