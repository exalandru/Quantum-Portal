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
                            installs: Installs(requirements: [], installed: []), installed: installed, installedBundleIds: [])[0]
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

