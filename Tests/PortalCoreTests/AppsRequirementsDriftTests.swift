import XCTest
@testable import PortalCore

/// apps.json requirements must mirror each app's own quantum-requirements.json (fix with scripts/sync-apps-json.py).
final class AppsRequirementsDriftTests: XCTestCase {
    static let sources = ["qis": "QuantumImageStudio/src/app/Sources/QISCore", "qu": "QuantumUpscaler/src/app/Sources/QUCore",
                          "qmc": "QuantumMusicComposer/src/app/Sources/QMCCore"]

    func testAppsJsonRequirementsMatchTheAppsOwnFiles() throws {
        let suite = AppCatalogueTests.repoRoot.deletingLastPathComponent()
        let data = try Data(contentsOf: AppCatalogueTests.repoRoot.appendingPathComponent("releases/apps.json"))
        let apps = try XCTUnwrap((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["apps"] as? [[String: Any]])
        var checked = 0
        for app in apps {
            let id = app["appId"] as! String
            guard let dir = Self.sources[id] else { continue }
            let file = suite.appendingPathComponent(dir).appendingPathComponent("Resources/quantum-requirements.json")
            guard FileManager.default.fileExists(atPath: file.path) else { continue }
            let theirs = try XCTUnwrap((try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])?["models"] as? [NSDictionary])
            let ours = try XCTUnwrap(app["requirements"] as? [NSDictionary])
            XCTAssertEqual(ours, theirs, "\(id): apps.json requirements drifted from its quantum-requirements.json; run scripts/sync-apps-json.py && make sync")
            checked += 1
        }
        if checked == 0 { throw XCTSkip("no sibling app repos next to QuantumPortal") }
    }

    func testQISListsTheContentFilter() throws {
        let c = try AppsCatalogue.bundled()
        let qis = try XCTUnwrap(c.apps.first { $0.appId == "qis" })
        XCTAssertTrue(qis.requirements.contains { $0.modelId == "content-filter-freepik" })
    }
}
