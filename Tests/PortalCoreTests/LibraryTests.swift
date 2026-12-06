import XCTest
import QuantumStore
@testable import PortalCore

final class LibraryTests: XCTestCase {
    func req(_ id: String, _ v: Variant = .q8) -> AppRequirement {
        AppRequirement(modelId: id, minRelease: 1, defaultVariant: v, optional: true)
    }
    func app(_ id: String, _ reqs: [AppRequirement], release: AppRelease? = nil) -> AppEntry {
        AppEntry(appId: id, bundleId: "com.exalandru.\(id)", displayName: id.uppercased(), summary: "", requirements: reqs, release: release)
    }
    func variant(_ bytes: Int64?, estimated: Int64? = nil) -> CatalogueVariant {
        CatalogueVariant(manifest: nil, totalBytes: bytes, estimatedBytes: estimated)
    }
    func entry(_ id: String, _ sizes: [String: Int64]) -> CatalogueEntry {
        CatalogueEntry(modelId: id, displayName: "Model \(id)", origin: .published,
                       license: CatalogueLicense(id: "apache-2.0", name: "Apache 2.0", acceptance: .none),
                       release: 1, variants: sizes.mapValues { variant($0) })
    }
    func installed(_ id: String, _ v: Variant) -> InstalledModel {
        InstalledModel(modelId: id, variant: v, release: 1, manifestSha256: String(repeating: "0", count: 64),
                       origin: .published, installedAt: "2026-12-06T10:00:00Z")
    }
    func release(_ version: String) -> AppRelease {
        AppRelease(version: version, channel: "stable", minMacOS: "14.0",
                   asset: AppAsset(url: "https://github.com/exalandru/quantum-releases/releases/download/x/x.zip",
                                   sha256: String(repeating: "b", count: 64), bytes: 1))
    }

    func testNewerReleaseMeansUpdateAvailable() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [
            app("a", [], release: release("1.10.0")), app("b", [], release: release("1.0.0")),
            app("c", [], release: release("2.0.0")),
        ])
        let rows = Library.rows(apps: apps, catalogue: nil, installs: Installs(requirements: [], installed: []),
                                installedVersions: ["com.exalandru.a": "1.9.0", "com.exalandru.b": "1.0"])
        XCTAssertEqual(rows[0].state, .installed(version: "1.9.0"))
        XCTAssertEqual(rows[0].updateAvailable, "1.10.0")
        XCTAssertNil(rows[1].updateAvailable)          // 1.0 == 1.0.0
        XCTAssertEqual(rows[2].state, .notInstalled)
        XCTAssertNil(rows[2].updateAvailable)          // not installed: Get, not Update
    }

    func testRequirementAbsentFromCatalogueIsNotPublishedRowNotDropped() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [app("a", [req("m1"), req("ghost")])])
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [entry("m1", ["q8": 100])])
        let row = Library.rows(apps: apps, catalogue: cat, installs: Installs(requirements: [], installed: []),
                               installedVersions: [:])[0]
        XCTAssertEqual(row.models.map(\.modelId), ["m1", "ghost"])
        XCTAssertEqual(row.models[1].state, .notPublished)
        XCTAssertEqual(row.models[0].state, .notInstalled)
        // No catalogue at all: every row is "not published".
        let none = Library.rows(apps: apps, catalogue: nil, installs: Installs(requirements: [], installed: []),
                                installedVersions: [:])[0]
        XCTAssertEqual(none.models.map(\.state), [.notPublished, .notPublished])
        XCTAssertNil(none.modelBytes)
    }

    func testSharedModelListsBothApps() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [
            app("a", [req("shared"), req("only-a")]), app("b", [req("shared")]), app("c", [req("only-a")]),
        ])
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [entry("shared", ["q8": 1]), entry("only-a", ["q8": 1])])
        let rows = Library.rows(apps: apps, catalogue: cat, installs: Installs(requirements: [], installed: []), installedVersions: [:])
        XCTAssertEqual(rows[0].models[0].alsoUsedBy, ["b"])
        XCTAssertEqual(rows[1].models[0].alsoUsedBy, ["a"])
        XCTAssertEqual(rows[0].models[1].alsoUsedBy, ["c"])
    }

    func testSizeSumsExact() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [
            app("a", [req("m1", .q8), req("m2", .q6), req("m3", .q8)]),
        ])
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [
            entry("m1", ["q8": 1_000, "q6": 800, "q4": 600]),
            entry("m2", ["q8": 2_000, "q6": 1_500, "q4": 1_000]),
            entry("m3", ["q8": 40, "q4": 10]),
        ])
        // Nothing installed: sum of the DEFAULT variants (m1 q8 + m2 q6 + m3 q8), labelled as defaults.
        let none = Library.rows(apps: apps, catalogue: cat, installs: Installs(requirements: [], installed: []),
                                installedVersions: [:])[0]
        XCTAssertEqual(none.modelBytes, 1_000 + 1_500 + 40)
        XCTAssertTrue(none.modelBytesAreDefaults)

        // m1 installed as q4, m2 as q8: sum of the installed variants only.
        let inst = Installs(
            requirements: [InstallRequirement(app: "a", modelId: "m1", variant: .q4, minRelease: 1)],
            installed: [installed("m1", .q4), installed("m2", .q8)])
        let row = Library.rows(apps: apps, catalogue: cat, installs: inst, installedVersions: [:])[0]
        XCTAssertEqual(row.models[0].state, .installed(.q4))
        XCTAssertEqual(row.models[1].state, .installed(.q8))
        XCTAssertEqual(row.models[2].state, .notInstalled)
        XCTAssertEqual(row.modelBytes, 600 + 2_000)
        XCTAssertFalse(row.modelBytesAreDefaults)
        XCTAssertEqual(row.models[0].variants.map(\.variant), [.q8, .q6, .q4])
    }

    func testUnknownSizeMakesTotalUnknownNotZero() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [app("a", [req("m1")])])
        let e = CatalogueEntry(modelId: "m1", displayName: "M", origin: .published,
                               license: CatalogueLicense(id: "x", acceptance: .none), release: 1,
                               variants: ["q8": variant(nil)])
        let row = Library.rows(apps: apps, catalogue: Catalogue(sequence: 1, generatedAt: "t", models: [e]),
                               installs: Installs(requirements: [], installed: []), installedVersions: [:])[0]
        XCTAssertNil(row.modelBytes)
    }

    func testStoreRootResolution() {
        XCTAssertEqual(StoreHost.resolveRoot(environment: ["QP_STORE_ROOT": "/tmp/x"]).path, "/tmp/x")
        XCTAssertEqual(StoreHost.resolveRoot(environment: [:]).path, "$QUANTUM_DEV_DATA/QuantumStore")
    }
}
