import QuantumStore
import XCTest
@testable import PortalCore

final class InterruptedInstallSweepTests: XCTestCase {
    private var scratch: URL!
    private var apps: URL!
    private var staging: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        scratch = fm.temporaryDirectory.appendingPathComponent("portal-sweep-\(UUID().uuidString)", isDirectory: true)
        apps = scratch.appendingPathComponent("Applications", isDirectory: true)
        staging = scratch.appendingPathComponent("staging", isDirectory: true)
        try fm.createDirectory(at: apps, withIntermediateDirectories: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? fm.removeItem(at: scratch) }

    private func bundle(_ url: URL, marker: String) throws {
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        try Data(marker.utf8).write(to: url.appendingPathComponent("marker"))
    }
    private func marker(_ url: URL) -> String? {
        (try? Data(contentsOf: url.appendingPathComponent("marker"))).flatMap { String(data: $0, encoding: .utf8) }
    }
    private func names(_ dir: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).sorted() }
    private func sweep(mounter: FakeMounter = FakeMounter(layout: []), isMount: @escaping @Sendable (URL) -> Bool = { _ in false }) -> InterruptedInstallSweep.Report {
        InterruptedInstallSweep.run(applicationDirectories: [apps], stagingRoot: staging, mounter: mounter, isMountPoint: isMount)
    }

    func testOldBundleRestoredWhenTheReplaceWasInterrupted() throws {
        let dir = apps.appendingPathComponent(".QuantumPortal-\(UUID().uuidString)", isDirectory: true)
        try bundle(dir.appendingPathComponent("old/X.app"), marker: "old")
        try bundle(dir.appendingPathComponent("new/X.app"), marker: "new")
        let report = sweep()
        XCTAssertEqual(names(apps), ["X.app"])
        XCTAssertEqual(marker(apps.appendingPathComponent("X.app")), "old")
        XCTAssertEqual(report.restored.map(\.lastPathComponent), ["X.app"])
        XCTAssertEqual(report.removedStaging.count, 1)
    }

    func testPresentBundleIsKeptAndStagingRemoved() throws {
        try bundle(apps.appendingPathComponent("X.app"), marker: "current")
        let dir = apps.appendingPathComponent(".QuantumPortal-\(UUID().uuidString)", isDirectory: true)
        try bundle(dir.appendingPathComponent("old/X.app"), marker: "old")
        _ = sweep()
        XCTAssertEqual(names(apps), ["X.app"])
        XCTAssertEqual(marker(apps.appendingPathComponent("X.app")), "current")
    }

    func testEmptyOrForeignStagingRemovedWithoutTouchingNeighbours() throws {
        try bundle(apps.appendingPathComponent("Neighbour.app"), marker: "n")
        try fm.createDirectory(at: apps.appendingPathComponent(".QuantumPortal-empty"), withIntermediateDirectories: true)
        let foreign = apps.appendingPathComponent(".QuantumPortal-foreign", isDirectory: true)
        try fm.createDirectory(at: foreign.appendingPathComponent("new"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: foreign.appendingPathComponent("stray.txt"))
        _ = sweep()
        XCTAssertEqual(names(apps), ["Neighbour.app"])
        XCTAssertEqual(marker(apps.appendingPathComponent("Neighbour.app")), "n")
    }

    func testUnrelatedDotDirectoryIsLeftAlone() throws {
        for name in [".Other", ".QuantumPortal", ".Quantum-Portal-x"] {
            try fm.createDirectory(at: apps.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        try bundle(apps.appendingPathComponent(".Other/old/X.app"), marker: "o")
        _ = sweep()
        XCTAssertEqual(names(apps), [".Other", ".Quantum-Portal-x", ".QuantumPortal"])
        XCTAssertEqual(marker(apps.appendingPathComponent(".Other/old/X.app")), "o")
    }

    func testStagingIsKeptWhenTheBundleCannotBePutBack() throws {
        struct Failing: FileOperating {
            let base = SystemFiles()
            func exists(_ url: URL) -> Bool { base.exists(url) }
            func makeDirectory(_ url: URL) throws { try base.makeDirectory(url) }
            func list(_ dir: URL) throws -> [URL] { try base.list(dir) }
            func copyBundle(_ from: URL, to: URL) throws { try base.copyBundle(from, to: to) }
            func move(_ from: URL, to: URL) throws { throw AppInstallError.replaceFailed("fake") }
            func remove(_ url: URL) throws { try base.remove(url) }
            func trash(_ url: URL) throws -> URL? { nil }
            func fileSize(_ url: URL) -> Int64? { base.fileSize(url) }
            func isWritableDirectory(_ url: URL) -> Bool { true }
        }
        let dir = apps.appendingPathComponent(".QuantumPortal-keep", isDirectory: true)
        try bundle(dir.appendingPathComponent("old/X.app"), marker: "old")
        let report = InterruptedInstallSweep.run(applicationDirectories: [apps], stagingRoot: staging, files: Failing(),
                                                 mounter: FakeMounter(layout: []), isMountPoint: { _ in false })
        XCTAssertEqual(marker(dir.appendingPathComponent("old/X.app")), "old")
        XCTAssertEqual(report.failures.count, 1)
    }

    func testStaleMountDirectoriesDetachedOnlyWhenMountedAndAlwaysRemoved() throws {
        let mounted = staging.appendingPathComponent("mnt-\(UUID().uuidString)", isDirectory: true)
        let plain = staging.appendingPathComponent("mnt-\(UUID().uuidString)", isDirectory: true)
        let other = staging.appendingPathComponent("Foo.dmg.part")
        for d in [mounted, plain] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
        try Data("x".utf8).write(to: other)
        let mounter = FakeMounter(layout: [])
        let report = sweep(mounter: mounter, isMount: { $0.lastPathComponent == mounted.lastPathComponent })
        XCTAssertEqual(mounter.detached.map(\.lastPathComponent), [mounted.lastPathComponent])
        XCTAssertEqual(names(staging), ["Foo.dmg.part"])
        XCTAssertEqual(report.removedMountDirectories.count, 2)
    }

    func testAMountThatCannotBeDetachedIsNotRemoved() throws {
        struct Stuck: ImageMounting {
            func attach(_ dmg: URL, at mountPoint: URL) throws {}
            func detach(_ mountPoint: URL) throws { throw AppInstallError.mountFailed("busy") }
        }
        let mounted = staging.appendingPathComponent("mnt-stuck", isDirectory: true)
        try fm.createDirectory(at: mounted, withIntermediateDirectories: true)
        let report = InterruptedInstallSweep.run(applicationDirectories: [], stagingRoot: staging, mounter: Stuck(), isMountPoint: { _ in true })
        XCTAssertTrue(fm.fileExists(atPath: mounted.path))
        XCTAssertEqual(report.failures.count, 1)
    }

    func testPlainDirectoryIsNotAMountPoint() {
        XCTAssertFalse(InterruptedInstallSweep.isMountPoint(staging))
    }
}

final class CatalogueFailureTests: XCTestCase {
    func testRefusedErrors() {
        XCTAssertEqual(CatalogueFailure.classify(StoreError.catalogueRollback(have: 5, got: 4)), .refused)
        XCTAssertEqual(CatalogueFailure.classify(StoreError.catalogueConflict), .refused)
        XCTAssertEqual(CatalogueFailure.classify(StoreError.notCanonical), .refused)
        XCTAssertEqual(CatalogueFailure.classify(StoreError.integrity("catalogue longer than 16 bytes")), .refused)
        XCTAssertEqual(CatalogueFailure.classify(FormatError.malformed("x")), .refused)
        XCTAssertEqual(CatalogueFailure.classify(FormatError.invalidSequence(0)), .refused)
    }

    func testUpdateRequiredIsItsOwnOutcome() {
        for reason in [UpdateReason.schema("quantum-catalog/2"), .storeClient(9), .minClient(9)] {
            XCTAssertEqual(CatalogueFailure.classify(StoreError.updateRequired(reason)), .updateRequired)
        }
        XCTAssertEqual(CatalogueFailure.updateRequired.tagText, "Update Quantum Portal")
        XCTAssertNotEqual(CatalogueFailure.updateRequired.tagText, CatalogueFailure.offline.tagText)
        XCTAssertNotEqual(CatalogueFailure.updateRequired.tagText, CatalogueFailure.refused.tagText)
        let sentence = CatalogueFailure.updateRequired.sentence
        XCTAssertEqual(sentence, "This version of Quantum Portal cannot read the model catalogue or the model store. Update Quantum Portal, then try again.")
        XCTAssertNil(CatalogueFailure.offline.sentence)
        XCTAssertNil(CatalogueFailure.refused.sentence)
    }

    func testSkippedEntriesLine() {
        XCTAssertNil(CatalogueFailure.skippedEntriesLine(count: 0))
        XCTAssertEqual(CatalogueFailure.skippedEntriesLine(count: 1), "1 model needs a newer version of Quantum Portal.")
        XCTAssertEqual(CatalogueFailure.skippedEntriesLine(count: 3), "3 models need a newer version of Quantum Portal.")
    }

    func testEverythingElseIsOffline() {
        XCTAssertEqual(CatalogueFailure.classify(URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(CatalogueFailure.classify(StoreError.http(503)), .offline)
        XCTAssertEqual(CatalogueFailure.classify(StoreError.io(errno: 5, path: "/x")), .offline)
        XCTAssertEqual(CatalogueFailure.classify(CancellationError()), .offline)
    }

    func testTagText() {
        XCTAssertEqual(CatalogueFailure.offline.tagText, "Offline")
        XCTAssertEqual(CatalogueFailure.refused.tagText, "Catalogue refused")
    }
}
