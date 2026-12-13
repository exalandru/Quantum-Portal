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
        XCTAssertEqual(c.apps.map(\.appId), ["qis", "qu", "qmc", "qme"])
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
        XCTAssertEqual(c.apps.map(\.githubRepo), ["Quantum-Image-Studio", "Quantum-Upscaler",
                                                  "Quantum-Music-Composer", "Quantum-Media-Encoder"])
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
        XCTAssertNil(AppsCatalogue.requiredTeamID, "the test runner is not Developer ID signed: the interim rule")
        XCTAssertNil(SuiteSignature.ownDeveloperIDTeam())
        // The requirement of a signed Portal parses, pins the team and asks for notarization; a malformed id gives none.
        let text = try XCTUnwrap(SuiteSignature.requirementText(teamID: "AB12CD34EF"))
        var requirement: SecRequirement?
        XCTAssertEqual(SecRequirementCreateWithString(text as CFString, [], &requirement), errSecSuccess)
        XCTAssertTrue(text.contains("certificate leaf[subject.OU] = \"AB12CD34EF\"") && text.hasSuffix(" and notarized"))
        for bad in ["", "short", "AB12CD34EF\" or anchor apple", "ab12cd34ef", "AB12CD34EFG"] {
            XCTAssertNil(SuiteSignature.requirementText(teamID: bad), bad)
        }
    }

    func testUnknownSchemaRefused() throws {
        let data = try canonical { $0.schema = "quantum-apps/2" }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data)) {
            XCTAssertEqual($0 as? AppsError, .unsupportedSchema("quantum-apps/2"))
        }
    }

    // MARK: description + website (D-b)

    func testRealAppsHaveDescriptionAndWebsite() throws {
        let c = try AppsCatalogue.decodeCanonical(try realBytes())
        for a in c.apps {
            XCTAssertFalse(a.description.isEmpty, a.appId)
            XCTAssertTrue(a.website.hasPrefix("https://www.exalandru.com/"), a.appId)
        }
    }

    func testDescriptionAndWebsiteAreRequiredKeys() throws {
        for key in ["description", "website"] {
            var tree = try XCTUnwrap(JSONSerialization.jsonObject(with: realBytes()) as? [String: Any])
            var apps = try XCTUnwrap(tree["apps"] as? [[String: Any]])
            apps[0].removeValue(forKey: key)
            tree["apps"] = apps
            let data = CanonicalJSON.encode(try JSONValue(jsonData: JSONSerialization.data(withJSONObject: tree)))
            XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data), key) {
                guard case .malformed = $0 as? AppsError else { return XCTFail("\($0)") }
            }
        }
    }

    func testEmptyDescriptionRefused() throws {
        let data = try canonical { $0.apps[0].description = "  " }
        XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data)) { XCTAssertEqual($0 as? AppsError, .invalidDescription(appId: "qis")) }
    }

    func testBadWebsiteHostRefused() throws {
        let bad = ["", "http://www.exalandru.com/x", "https://exalandru.com/x", "https://www.exalandru.com.evil.com/",
                   "https://evil.com/https://www.exalandru.com/", "https://www.exalandru.com@evil.com/", "https://www.exalandru.com:8443/",
                   "https://user@www.exalandru.com/", "https://www.exalandru.com/a b", "file:///etc/passwd"]
        for site in bad {
            let data = try canonical { $0.apps[0].website = site }
            XCTAssertThrowsError(try AppsCatalogue.decodeCanonical(data), site) {
                XCTAssertEqual($0 as? AppsError, .invalidWebsite(appId: "qis", website: site))
            }
        }
        _ = try AppsCatalogue.decodeCanonical(try canonical { $0.apps[0].website = "https://www.exalandru.com/quantum-image-studio" })
    }
}
