import XCTest
import QuantumStore
@testable import PortalCore

/// Portal side of the shared-store sync (spec §4.4): a model another app is downloading is not "Not installed",
/// and a second process sees installs and records made through the same root.
final class StoreSyncTests: XCTestCase {
    private func entry(_ id: String) -> CatalogueEntry {
        CatalogueEntry(modelId: id, displayName: id, origin: .published, license: CatalogueLicense(id: "l", acceptance: .none), release: 1,
                       variants: ["q6": CatalogueVariant(manifest: nil, totalBytes: 400, estimatedBytes: nil)])
    }
    private func apps() -> AppsCatalogue {
        AppsCatalogue(sequence: 1, generatedAt: "t", apps: [AppEntry(appId: "qis", bundleId: "com.exalandru.qis", displayName: "Image Studio", summary: "", githubRepo: "R",
            requirements: [AppRequirement(modelId: "qwen", minRelease: 1, defaultVariant: .q6, optional: true)])])
    }
    private func root() throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("portal-sync-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    func testDownloadInAnotherAppShowsOnCardAndRowInsteadOfNotInstalled() async throws {
        let r = try root(); defer { try? FileManager.default.removeItem(at: r) }
        let qis = ModelStore(layout: StoreLayout(root: r), bundleId: "com.exalandru.qis")
        let portal = ModelStore(layout: StoreLayout(root: r), bundleId: "com.exalandru.portal")
        try await qis.open(); try await portal.open()
        let tracker = try await qis.claimDownload(modelId: "qwen", variant: .q6, bytesTotal: 400)
        tracker.update(bytesDone: 100)

        let downloads = portal.activeDownloads()
        XCTAssertEqual(downloads.map(\.bundleId), ["com.exalandru.qis"])
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [entry("qwen")])
        let none = Installs(requirements: [], installed: [])
        let card = ModelsLibrary.cards(catalogue: cat, apps: apps(), installs: none, installed: [], installedBundleIds: [], downloads: downloads)[0]
        XCTAssertEqual(card.downloadingElsewhere?.bundleId, "com.exalandru.qis")
        XCTAssertFalse(card.isInstalled)
        let row = Library.rows(apps: apps(), catalogue: cat, installs: none, installedVersions: [:], downloads: downloads)[0].models[0]
        XCTAssertEqual(row.downloadingElsewhere?.modelId, "qwen")
        XCTAssertEqual(row.state, .notInstalled)

        // Nothing recorded → the plain "Not installed" state.
        XCTAssertNil(ModelsLibrary.cards(catalogue: cat, apps: apps(), installs: none, installed: [], installedBundleIds: [])[0].downloadingElsewhere)

        // The record goes with the download; the Portal sees it end.
        tracker.finish()
        XCTAssertTrue(portal.activeDownloads().isEmpty)
    }

    func testStoreHostsOnOneRootSeeEachOthersInstallsAndChanges() async throws {
        let r = try root(); defer { try? FileManager.default.removeItem(at: r) }
        let a = StoreHost(root: r), b = StoreHost(root: r)
        try await a.open(); try await b.open()
        let fired = expectation(description: "observer")
        fired.assertForOverFulfill = false
        let observer = await MainActor.run { StoreChanges.observe(root: r, debounce: 0.1) { fired.fulfill() } }
        try await a.store.mutateInstalls { $0.requirements.append(InstallRequirement(app: "com.exalandru.qis", modelId: "qwen", variant: .q6, minRelease: 1)) }
        await fulfillment(of: [fired], timeout: 5)
        observer.cancel()
        let seen = try await b.installs()
        XCTAssertEqual(seen.requirements.map(\.modelId), ["qwen"])
    }
}
