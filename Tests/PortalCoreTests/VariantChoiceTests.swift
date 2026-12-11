import XCTest
import QuantumStore
@testable import PortalCore

final class VariantChoiceTests: XCTestCase {
    func entry(_ id: String, _ sizes: [String: Int64]) -> CatalogueEntry {
        CatalogueEntry(modelId: id, displayName: id, origin: .published,
                       license: CatalogueLicense(id: "l", acceptance: .none), release: 1,
                       variants: sizes.mapValues { CatalogueVariant(manifest: nil, totalBytes: $0, estimatedBytes: nil) })
    }
    func apps(default v: Variant) -> AppsCatalogue {
        AppsCatalogue(sequence: 1, generatedAt: "t", apps: [AppEntry(appId: "a", bundleId: "com.exalandru.a", displayName: "A", summary: "", githubRepo: "R",
            requirements: [AppRequirement(modelId: "m", minRelease: 1, defaultVariant: v, optional: true)])])
    }
    func card(_ e: CatalogueEntry, _ a: AppsCatalogue, installed: [InstalledBlobs] = []) -> ModelCard {
        ModelsLibrary.cards(catalogue: Catalogue(sequence: 1, generatedAt: "t", models: [e]), apps: a,
                            installs: Installs(requirements: [], installed: []), installed: installed, installedAppIds: [])[0]
    }

    func testMultiVariantOffersChoiceWithRecommendedPreselected() {
        let c = card(entry("m", ["q8": 30, "q6": 24, "q4": 18]), apps(default: .q6))
        XCTAssertTrue(c.offersVariantChoice)
        XCTAssertEqual(c.recommendedVariant(apps: apps(default: .q6)), .q6)
        XCTAssertEqual(ModelCard.pickable.filter { c.size(of: $0) != nil }, [.q8, .q6, .q4])
    }

    func testMissingVariantsAreNotOfferedAndRecommendedFallsBack() {
        let c = card(entry("m", ["q8": 30, "q4": 18]), apps(default: .q6))
        XCTAssertTrue(c.offersVariantChoice)
        XCTAssertNil(c.size(of: .q6))
        XCTAssertEqual(c.recommendedVariant(apps: apps(default: .q6)), .q8)
    }

    func testSingleVariantAndNativeAreOneClick() {
        XCTAssertFalse(card(entry("m", ["q8": 30]), apps(default: .q8)).offersVariantChoice)
        let n = card(entry("m", ["native": 5]), apps(default: .native))
        XCTAssertFalse(n.offersVariantChoice)
        XCTAssertEqual(n.recommendedVariant(apps: apps(default: .native)), .native)
    }

    func testInstalledModelDoesNotOfferGetChoice() {
        let inst = InstalledBlobs(modelId: "m", variant: .q8, release: 1, blobs: [:])
        XCTAssertFalse(card(entry("m", ["q8": 30, "q4": 18]), apps(default: .q8), installed: [inst]).offersVariantChoice)
    }
}

final class RemovableModelTests: XCTestCase {
    func app(_ id: String, _ name: String, optional: Bool?) -> AppEntry {
        AppEntry(appId: id, bundleId: "com.exalandru.\(id)", displayName: name, summary: "", githubRepo: "R",
                 requirements: optional.map { [AppRequirement(modelId: "m", minRelease: 1, defaultVariant: .q8, optional: $0)] } ?? [])
    }
    func card(_ apps: [AppEntry], installedIds: Set<String>) -> (ModelCard, AppsCatalogue) {
        let e = CatalogueEntry(modelId: "m", displayName: "m", origin: .published, license: CatalogueLicense(id: "l", acceptance: .none),
                               release: 1, variants: ["q8": CatalogueVariant(manifest: nil, totalBytes: 1, estimatedBytes: nil)])
        let a = AppsCatalogue(sequence: 1, generatedAt: "t", apps: apps)
        let c = ModelsLibrary.cards(catalogue: Catalogue(sequence: 1, generatedAt: "t", models: [e]), apps: a,
                                    installs: Installs(requirements: [], installed: []), installed: [], installedAppIds: installedIds)[0]
        return (c, a)
    }
    func testOptionalOnlyIsRemovable() {
        let (c, a) = card([app("qis", "Quantum Image Studio", optional: true)], installedIds: ["qis"])
        XCTAssertTrue(c.isRemovable(apps: a))
        XCTAssertEqual(c.removeHelp(apps: a), "Remove\u{2026}")
        XCTAssertEqual(c.whyLine(apps: a), "Used by Quantum Image Studio \u{00B7} optional")
    }
    func testAnyRequiredLocks() {
        let (c, a) = card([app("qis", "Quantum Image Studio", optional: false), app("qmc", "Quantum Music Composer", optional: true)],
                          installedIds: ["qis", "qmc"])
        XCTAssertFalse(c.isRemovable(apps: a))
        XCTAssertEqual(c.requiredBy(apps: a), ["Quantum Image Studio"])
        XCTAssertEqual(c.removeHelp(apps: a), "Needed by Quantum Image Studio \u{00B7} removed with the app")
        XCTAssertEqual(c.whyLine(apps: a), "Needed by Quantum Image Studio \u{00B7} removed with the app")
    }
    func testRequiredByUninstalledAppDoesNotLock() {
        let (c, a) = card([app("qis", "Quantum Image Studio", optional: false)], installedIds: [])
        XCTAssertTrue(c.isRemovable(apps: a))
    }
    func testNotListedIsRemovable() {
        let (c, a) = card([app("qme", "Quantum Media Encoder", optional: nil)], installedIds: ["qme"])
        XCTAssertTrue(c.isRemovable(apps: a))
        XCTAssertEqual(c.whyLine(apps: a), "No installed app needs it.")
    }
    func testTwoRequiredAppsTooltip() {
        let (c, a) = card([app("a", "A", optional: false), app("b", "B", optional: false)], installedIds: ["a", "b"])
        XCTAssertEqual(c.removeHelp(apps: a), "Needed by A and B \u{00B7} removed with the app")
    }
}
