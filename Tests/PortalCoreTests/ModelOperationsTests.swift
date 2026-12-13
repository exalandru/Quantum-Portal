import XCTest
import QuantumStore
@testable import PortalCore

final class ModelOperationsTests: XCTestCase {
    let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [
        AppEntry(appId: "qa", bundleId: "com.exalandru.qa", displayName: "Quantum A", summary: "", githubRepo: "Repo",
                 requirements: [AppRequirement(modelId: "fm", minRelease: 1, defaultVariant: .q6, optional: true)]),
        AppEntry(appId: "qb", bundleId: "com.exalandru.qb", displayName: "Quantum B", summary: "", githubRepo: "Repo",
                 requirements: [AppRequirement(modelId: "fm", minRelease: 1, defaultVariant: .q6, optional: true)]),
    ])

    func manifestFiles(_ layout: StoreLayout) -> [String] { files(under: layout.manifestsDir) }
    func blobFiles(_ layout: StoreLayout) -> [String] { files(under: layout.blobsDir) }

    // Witness 4: fake click-through entry + in-memory transport.
    func testDecliningTheLicenseWritesNothing() async throws {
        let t = MemoryTransport()
        let entry = try twoVariantModel("fm", into: t, acceptance: .clickThrough)
        let (store, layout) = try freshStore()
        let prompts = PromptLog()
        let outcome = try await ModelOperations.get(
            store: store, entry: entry, variant: .q6, holders: [AppHolder(app: "com.exalandru.qa", minRelease: 1)],
            transport: t) { p in prompts.add(p); return false }
        XCTAssertEqual(outcome, .declined)
        XCTAssertEqual(prompts.all.count, 1)
        let installs = try await store.installs()
        XCTAssertTrue(installs.installed.isEmpty); XCTAssertTrue(installs.requirements.isEmpty)
        XCTAssertEqual(manifestFiles(layout), [])
        XCTAssertEqual(blobFiles(layout), [])
        XCTAssertTrue(t.calls.allSatisfy { $0.url.hasSuffix("quantum-model.json") }, "no blob may be requested: \(t.calls)")
    }

    func testAcceptingTheLicenseInstallsAndRecordsAcceptance() async throws {
        let t = MemoryTransport()
        let entry = try twoVariantModel("fm", into: t, acceptance: .clickThrough)
        let (store, layout) = try freshStore()
        let prompts = PromptLog()
        let outcome = try await ModelOperations.get(
            store: store, entry: entry, variant: .q6, holders: [AppHolder(app: "com.exalandru.qa", minRelease: 1)],
            transport: t) { p in prompts.add(p); return true }
        XCTAssertEqual(outcome, .installed)
        let installs = try await store.installs()
        XCTAssertEqual(installs.installed.count, 1)
        XCTAssertNotNil(installs.installed[0].licenseAcceptedAt)
        XCTAssertEqual(installs.installed[0].licenseId, "fake-license")
        XCTAssertEqual(manifestFiles(layout).count, 1)
        XCTAssertEqual(blobFiles(layout).count, 2)

        // The sheet content for that prompt.
        let content = LicenseSheetContent(prompt: prompts.all[0], entry: entry)
        XCTAssertFalse(content.converted)
        XCTAssertEqual(content.title, "Get Fake fm")
        XCTAssertEqual(content.licenseName, "Fake Research License")
        XCTAssertEqual(content.label, "Research only")
        XCTAssertEqual(content.restrictions, ["No commercial use"])
        XCTAssertEqual(content.acceptTitle, "Accept & Download")
        XCTAssertEqual(content.licenseURL?.absoluteString,
                       "https://huggingface.co/quantum-suite/Fake-Quantum-MLX/blob/\(testRevision)/LICENSE")
    }

    func testConvertedOriginUsesTheConvertWording() async throws {
        let t = MemoryTransport()
        var entry = try twoVariantModel("fm", into: t, acceptance: .clickThrough)
        let (store, _) = try freshStore()
        let prompts = PromptLog()
        _ = try await ModelOperations.get(store: store, entry: entry, variant: .q6,
                                          holders: [AppHolder(app: "x", minRelease: 1)], transport: t) { p in prompts.add(p); return false }
        entry.origin = .localConversion   // LicensePrompt has no public init: reuse the one the store produced
        let c = LicenseSheetContent(prompt: try XCTUnwrap(prompts.all.first), entry: entry)
        XCTAssertTrue(c.converted)
        XCTAssertEqual(c.title, "Convert Fake fm on this Mac")
        XCTAssertEqual(c.acceptTitle, "Accept & Convert")
    }

    // D-b: one download, then the requirement for every app that lists the model.
    func testGetFromModelsViewRequiresEveryListingAppWithOneDownload() async throws {
        let t = MemoryTransport()
        let entry = try twoVariantModel("fm", into: t)
        let (store, _) = try freshStore()
        let holders = ModelOperations.holders(modelId: "fm", apps: apps, fallbackApp: "com.exalandru.portal")
        XCTAssertEqual(holders.map(\.app), ["com.exalandru.qa", "com.exalandru.qb"])
        _ = try await ModelOperations.get(store: store, entry: entry, variant: .q6, holders: holders, transport: t, acceptLicense: acceptAll)
        let installs = try await store.installs()
        XCTAssertEqual(installs.installed.count, 1)
        XCTAssertEqual(Set(installs.requirements.map(\.app)), ["com.exalandru.qa", "com.exalandru.qb"])
        let blobCalls = t.calls.filter { !$0.url.hasSuffix("quantum-model.json") }
        XCTAssertEqual(blobCalls.count, 2, "each blob downloaded once")
        XCTAssertEqual(ModelOperations.holders(modelId: "nobody", apps: apps, fallbackApp: "p"), [AppHolder(app: "p", minRelease: 1)])
    }

    // D-d: new variant first; a failure leaves the old one untouched.
    func testChangeVariantNeverRemovesBeforeTheNewOneIsInstalled() async throws {
        let t = MemoryTransport()
        let entry = try twoVariantModel("fm", into: t)
        let (store, layout) = try freshStore()
        let holders = ModelOperations.holders(modelId: "fm", apps: apps, fallbackApp: "x")
        _ = try await ModelOperations.get(store: store, entry: entry, variant: .q6, holders: holders, transport: t, acceptLicense: acceptAll)
        let before = try await store.installs()

        t.setFailing(fileURL("fm/q4/w.bin"), true)
        do {
            _ = try await ModelOperations.changeVariant(store: store, entry: entry, from: .q6, to: .q4, transport: t, acceptLicense: acceptAll)
            XCTFail("expected a transport error")
        } catch let e as FakeError { XCTAssertEqual(e.message, "network down") }
        let afterFail = try await store.installs()
        XCTAssertEqual(afterFail, before, "old variant and requirements intact after a failed switch")

        t.setFailing(fileURL("fm/q4/w.bin"), false)
        let result = try await ModelOperations.changeVariant(store: store, entry: entry, from: .q6, to: .q4, transport: t, acceptLicense: acceptAll)
        XCTAssertEqual(result.outcome, .installed)
        let after = try await store.installs()
        XCTAssertEqual(after.installed.map(\.variant), [.q4])
        XCTAssertEqual(Set(after.requirements.map(\.app)), ["com.exalandru.qa", "com.exalandru.qb"])
        XCTAssertTrue(after.requirements.allSatisfy { $0.variant == .q4 })
        // GC freed exactly the q6 exclusive weights; the shared common blob stays.
        XCTAssertEqual(result.gc?.removedBlobBytes, 200_000)
        XCTAssertEqual(blobFiles(layout).count, 2)
    }

    // D-c + witness 1 end to end: the sheet's figure equals what GC deleted.
    func testRemoveFreesExactlyThePlannedBytes() async throws {
        let t = MemoryTransport()
        let entry = try twoVariantModel("fm", into: t)
        let other = try buildEntry(modelId: "keep", variants: [
            FakeVariant(variant: .native, files: [FakeFile(remote: "keep/w.bin", logical: "w.bin", component: "m", data: pattern(30_000, seed: 5))])
        ], into: t)
        let (store, layout) = try freshStore()
        let holders = [AppHolder(app: "com.exalandru.qa", minRelease: 1)]
        _ = try await ModelOperations.get(store: store, entry: entry, variant: .q6, holders: holders, transport: t, acceptLicense: acceptAll)
        _ = try await ModelOperations.get(store: store, entry: entry, variant: .q4, holders: holders, transport: t, acceptLicense: acceptAll)
        _ = try await ModelOperations.get(store: store, entry: other, variant: .native, holders: holders, transport: t, acceptLicense: acceptAll)

        let bundles: Set<String> = ["com.exalandru.qa", "com.exalandru.qb"]
        let installs = try await store.installs()
        let blobs = InstalledBlobs.load(layout: layout, installs: installs)
        XCTAssertEqual(blobs.count, 3)
        let plan = try XCTUnwrap(RemovalPlan.make(modelId: "fm", installs: installs, installed: blobs, installedBundleIds: bundles, names: ModelUsage.names(apps: apps)))
        XCTAssertEqual(plan.variants.sorted { $0.rawValue < $1.rawValue }, [.q4, .q6])
        XCTAssertEqual(plan.bytesFreed, 50_000 + 200_000 + 200_000)
        // Names come from the store's requirement records (only A holds one here), not from apps.json (A and B list the model).
        XCTAssertEqual(plan.appNames, ["Quantum A"])

        let outcome = try await ModelOperations.remove(store: store, plan: plan)
        XCTAssertEqual(outcome.gc.removedBlobBytes, plan.bytesFreed)
        XCTAssertTrue(outcome.heldBy.isEmpty)
        let after = try await store.installs()
        XCTAssertEqual(after.installed.map(\.modelId), ["keep"])
        XCTAssertEqual(blobFiles(layout).count, 1)
        XCTAssertNil(RemovalPlan.make(modelId: "fm", installs: after, installed: InstalledBlobs.load(layout: layout, installs: after), installedBundleIds: bundles, names: ModelUsage.names(apps: apps)))
    }
}

final class PromptLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [LicensePrompt] = []
    func add(_ p: LicensePrompt) { lock.lock(); items.append(p); lock.unlock() }
    var all: [LicensePrompt] { lock.lock(); defer { lock.unlock() }; return items }
}
