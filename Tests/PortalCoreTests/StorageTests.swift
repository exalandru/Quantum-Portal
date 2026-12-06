import XCTest
import QuantumStore
@testable import PortalCore

final class StorageTests: XCTestCase {
    func blobs(_ pairs: [(String, Int64)]) -> [String: Int64] { Dictionary(uniqueKeysWithValues: pairs) }
    func inst(_ id: String, _ v: Variant, _ pairs: [(String, Int64)]) -> InstalledBlobs {
        InstalledBlobs(modelId: id, variant: v, release: 1, blobs: blobs(pairs))
    }
    func app(_ id: String, _ models: [String]) -> AppEntry {
        AppEntry(appId: id, bundleId: "com.exalandru.\(id)", displayName: "App \(id)", summary: "", githubRepo: "Repo",
                 requirements: models.map { AppRequirement(modelId: $0, minRelease: 1, defaultVariant: .q8, optional: true) })
    }

    // Witness 1: two variants share `common/` blobs; removing one frees only its exclusive blobs.
    func testBytesFreedCountsOnlyBlobsNoOtherVariantReferences() {
        let q8 = inst("m", .q8, [("common-a", 100), ("common-b", 50), ("q8-only", 1_000)])
        let q4 = inst("m", .q4, [("common-a", 100), ("common-b", 50), ("q4-only", 400)])
        let other = inst("n", .native, [("n-only", 7), ("common-b", 50)])
        let all = [q8, q4, other]
        XCTAssertEqual(StorageMath.bytesFreed(removing: [q8.key], installed: all), 1_000)
        XCTAssertEqual(StorageMath.bytesFreed(removing: [q4.key], installed: all), 400)
        // Removing both variants frees `common-a` as well, but not `common-b` (model n still holds it).
        XCTAssertEqual(StorageMath.bytesFreed(removing: [q8.key, q4.key], installed: all), 1_000 + 400 + 100)
        XCTAssertEqual(StorageMath.bytesFreed(removing: [], installed: all), 0)
    }

    // Witness 2: 2 apps share a model, 1 exclusive each.
    func testStorageBreakdownOnFixture() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [
            app("a", ["shared", "ax"]), app("b", ["shared", "by"]), app("c", ["cz"]),
        ])
        let installed = [
            inst("shared", .q8, [("s1", 600), ("s2", 400)]),   // 1000
            inst("ax", .q6, [("x1", 300)]),
            inst("by", .q4, [("y1", 50), ("s2", 400)]),         // s2 also in `shared`
            inst("orphan", .native, [("o1", 9)]),               // listed by no app
        ]
        let b = StorageMath.breakdown(installed: installed, apps: apps)
        XCTAssertEqual(b.totalBytes, 600 + 400 + 300 + 50 + 9)   // distinct blobs
        XCTAssertEqual(b.sharedBytes, 1_000)
        XCTAssertEqual(b.savedBytes, 1_000)                      // (2 apps − 1) × 1000
        XCTAssertEqual(b.perApp.map(\.appId), ["a", "b"])
        XCTAssertEqual(b.perApp.map(\.bytes), [300, 450])        // by = 50 + 400 (its own view of the model)
        XCTAssertEqual(b.unassignedBytes, 9)
        XCTAssertEqual(b.installedModelCount, 4)
        XCTAssertEqual(b.modelBytes["shared"], 1_000)
    }

    func testSavedBytesScaleWithTheNumberOfSharingApps() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [app("a", ["m"]), app("b", ["m"]), app("c", ["m"])])
        let b = StorageMath.breakdown(installed: [inst("m", .native, [("x", 100)])], apps: apps)
        XCTAssertEqual(b.savedBytes, 200)
        XCTAssertEqual(b.sharedBytes, 100)
        XCTAssertTrue(b.perApp.isEmpty)
    }

    func testRemovalSentence() {
        func plan(_ names: [String]) -> RemovalPlan {
            RemovalPlan(modelId: "m", variants: [.q8], requirements: [], appNames: names, bytesFreed: 0)
        }
        XCTAssertEqual(plan([]).usageSentence, "No app lists this model.")
        XCTAssertEqual(plan(["A"]).usageSentence, "A uses this model.")
        XCTAssertEqual(plan(["A", "B"]).usageSentence, "A and B use this model.")
        XCTAssertEqual(plan(["A", "B", "C"]).usageSentence, "A, B and C use this model.")
    }

    func testModelsLibraryFilters() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [app("a", ["p", "q"])])
        func e(_ id: String, _ o: Origin) -> CatalogueEntry {
            CatalogueEntry(modelId: id, displayName: id, origin: o, license: CatalogueLicense(id: "l", acceptance: .none),
                           release: 1, variants: ["q8": CatalogueVariant(totalBytes: 10)])
        }
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [e("p", .published), e("q", .published), e("c", .localConversion)])
        let installed = [inst("q", .q8, [("z", 10)])]
        func ids(_ f: ModelFilter) -> [String] {
            ModelsLibrary.cards(catalogue: cat, apps: apps, installs: Installs(requirements: [], installed: []),
                                installed: installed, installedAppIds: ["a"], filter: f).map(\.modelId)
        }
        XCTAssertEqual(ids(.all), ["q", "p", "c"])           // installed first
        XCTAssertEqual(ids(.published), ["q"])
        XCTAssertEqual(ids(.converted), ["c"])
        XCTAssertEqual(ids(.available), ["p", "c"])
        let q = ModelsLibrary.cards(catalogue: cat, apps: apps, installs: Installs(requirements: [], installed: []),
                                    installed: installed, installedAppIds: ["a"])[0]
        XCTAssertEqual(q.neededBy, ["a"])
        XCTAssertEqual(q.installedBytes, 10)
    }
}

final class CategoryTests: XCTestCase {
    func e(_ id: String, _ origin: Origin, _ category: String?) -> CatalogueEntry {
        CatalogueEntry(modelId: id, displayName: id, origin: origin, license: CatalogueLicense(id: "l", acceptance: .none),
                       release: 1, category: category, variants: ["q8": CatalogueVariant(totalBytes: 10)])
    }

    func testRawValuesAndFallback() {
        XCTAssertEqual(ModelCategory(raw: "text-encoder"), .textEncoder)
        XCTAssertEqual(ModelCategory(raw: "music"), .music)
        XCTAssertEqual(ModelCategory(raw: nil), .other)
        XCTAssertEqual(ModelCategory(raw: "something-new"), .other)
        XCTAssertEqual(ModelCategory.allCases.map(\.title), ["Image generation", "Video generation", "Upscaling", "Music & audio",
                                                              "Language models", "Text encoders", "Other"])
    }

    func testDecodeWithAndWithoutCategory() throws {
        func decode(_ extra: String) throws -> CatalogueEntry {
            let json = #"{"displayName":"M","license":{"acceptance":"none","id":"l"},"modelId":"mm","origin":"published","variants":{}\#(extra)}"#
            return try JSONDecoder().decode(CatalogueEntry.self, from: Data(json.utf8))
        }
        XCTAssertNil(try decode("").category)
        XCTAssertEqual(try decode(#","category":"upscaling""#).category, "upscaling")
        XCTAssertEqual(ModelCategory(raw: try decode(#","category":"holograms""#).category), .other)
    }

    func testCategoryFilterAndCountsCombineWithOrigin() {
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [])
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [
            e("img1", .published, "image"), e("img2", .localConversion, "image"), e("up1", .published, "upscaling"),
            e("enc", .published, "text-encoder"), e("mystery", .published, nil), e("odd", .upstream, "zzz"),
        ])
        let none = Installs(requirements: [], installed: [])
        let have = [InstalledBlobs(modelId: "img1", variant: .q8, release: 1, blobs: ["a": 1]),
                    InstalledBlobs(modelId: "up1", variant: .q8, release: 1, blobs: ["b": 1])]
        func cards(_ f: ModelFilter = .all, _ c: ModelCategory? = nil) -> [ModelCard] {
            ModelsLibrary.cards(catalogue: cat, apps: apps, installs: none, installed: have, installedAppIds: [], filter: f, category: c)
        }
        XCTAssertEqual(cards(.all, .image).map(\.modelId), ["img1", "img2"])
        XCTAssertEqual(cards(.all, .other).map(\.modelId), ["mystery", "odd"])
        XCTAssertEqual(cards(.converted, .image).map(\.modelId), ["img2"])
        XCTAssertEqual(cards(.converted, .upscaling).map(\.modelId), [])
        let counts = ModelsLibrary.categoryCounts(cards(.all))
        XCTAssertEqual(counts.map(\.category), [.image, .upscaling, .textEncoder, .other])   // only present ones, enum order
        XCTAssertEqual(counts.map(\.count), [2, 1, 1, 2])
        let published = ModelsLibrary.categoryCounts(cards(.published))
        XCTAssertEqual(published.map(\.category), [.image, .upscaling])   // installed published models only
        XCTAssertEqual(published.map(\.count), [1, 1])
        XCTAssertEqual(ModelsLibrary.categoryCounts(cards(.available)).map(\.count), [1, 1, 2])
        XCTAssertEqual(cards(.published, .image).count, published.first { $0.category == .image }?.count)
    }
}

final class SchedulerTests: XCTestCase {
    func key(_ m: String, _ v: Variant = .q8) -> ModelKey { ModelKey(modelId: m, variant: v) }

    // Witness 3.
    func testThreeGetsRunTwoAndQueueOne() {
        var s = OperationScheduler()
        XCTAssertEqual(s.enqueue(key("a")), .started)
        XCTAssertEqual(s.enqueue(key("b")), .started)
        XCTAssertEqual(s.enqueue(key("c")), .queued)
        XCTAssertEqual(s.running, [key("a"), key("b")])
        XCTAssertEqual(s.queued, [key("c")])
    }

    func testDuplicateGetOfSameModelVariantIsIgnored() {
        var s = OperationScheduler()
        _ = s.enqueue(key("a")); _ = s.enqueue(key("b")); _ = s.enqueue(key("c"))
        XCTAssertEqual(s.enqueue(key("a")), .duplicate)   // running
        XCTAssertEqual(s.enqueue(key("c")), .duplicate)   // queued
        XCTAssertEqual(s.running.count, 2); XCTAssertEqual(s.queued.count, 1)
        XCTAssertEqual(s.enqueue(key("a", .q4)), .queued) // another variant is another operation
    }

    func testCancelOfQueuedRemovesItAndCompletionStartsTheNextInOrder() {
        var s = OperationScheduler()
        for m in ["a", "b", "c", "d"] { _ = s.enqueue(key(m)) }
        XCTAssertEqual(s.cancel(key("c")), .wasQueued)
        XCTAssertEqual(s.queued, [key("d")])
        XCTAssertEqual(s.cancel(key("zzz")), .unknown)
        XCTAssertEqual(s.cancel(key("a")), .wasRunning)
        XCTAssertEqual(s.running, [key("a"), key("b")], "a running op keeps its slot until its task ends")
        XCTAssertEqual(s.finish(key("a")), [key("d")])
        XCTAssertEqual(s.running, [key("b"), key("d")])
        XCTAssertEqual(s.finish(key("b")), [])
        XCTAssertEqual(s.finish(key("d")), [])
        XCTAssertTrue(s.running.isEmpty && s.queued.isEmpty)
    }
}
