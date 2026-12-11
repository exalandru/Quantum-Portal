import CryptoKit
import XCTest
@testable import PortalCore

final class FakeDownloader: DMGDownloading, @unchecked Sendable {
    var data: Data
    private(set) var downloads = 0
    init(_ data: Data) { self.data = data }
    func download(_ url: URL, to part: URL, expectedSize: Int64, progress: @Sendable (Int64, Int64) -> Void) async throws {
        downloads += 1
        try data.write(to: part)
        progress(Int64(data.count), expectedSize)
    }
}

/// "Mounting" fills the mount point with `layout`; records every call.
final class FakeMounter: ImageMounting, @unchecked Sendable {
    var layout: [String]   // entries created in the mount point (names ending in .app become directories with a marker)
    var failAttach = false
    private(set) var attached: [URL] = []
    private(set) var detached: [URL] = []
    init(layout: [String]) { self.layout = layout }
    func attach(_ dmg: URL, at mountPoint: URL) throws {
        if failAttach { throw AppInstallError.mountFailed("fake") }
        attached.append(mountPoint)
        for name in layout {
            let u = mountPoint.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            try Data("new".utf8).write(to: u.appendingPathComponent("marker"))
        }
    }
    func detach(_ mountPoint: URL) throws {
        detached.append(mountPoint)
        for name in layout { try? FileManager.default.removeItem(at: mountPoint.appendingPathComponent(name)) }
    }
}

/// Bundle info from the marker file: "new" (from the image) or "old" (installed one).
final class FakeInspector: BundleInspecting, @unchecked Sendable {
    var newInfo = BundleInfo(bundleId: "com.exalandru.fake", version: "2.0.0")
    var oldInfo = BundleInfo(bundleId: "com.exalandru.fake", version: "1.0.0")
    var signatureError: AppInstallError?
    private(set) var verified: [URL] = []
    func info(of app: URL) -> BundleInfo {
        let marker = (try? String(contentsOf: app.appendingPathComponent("marker"), encoding: .utf8)) ?? ""
        return marker == "old" ? oldInfo : newInfo
    }
    func verifySignature(of app: URL, teamID: String?) throws {
        verified.append(app)
        if let signatureError { throw signatureError }
    }
}

/// Real files in a temp dir; the Trash is a folder, a move can be made to fail.
final class TestFiles: FileOperating, @unchecked Sendable {
    let real = SystemFiles()
    let trashDir: URL
    private let lock = NSLock()
    private var moves = 0
    var failMoveNumber: Int?        // 1-based index among moves whose source is not inside the staging root's dmg
    var failTrash = false
    private(set) var trashed: [URL] = []
    init(trashDir: URL) { self.trashDir = trashDir }

    func exists(_ url: URL) -> Bool { real.exists(url) }
    func makeDirectory(_ url: URL) throws { try real.makeDirectory(url) }
    func list(_ dir: URL) throws -> [URL] { try real.list(dir) }
    func copyBundle(_ from: URL, to: URL) throws { try real.copyBundle(from, to: to) }
    func move(_ from: URL, to: URL) throws {
        let counted = from.pathExtension == "app"
        if counted {
            let n = lock.withLock { moves += 1; return moves }
            if n == failMoveNumber { throw FakeError(message: "rename \(n) failed") }
        }
        try real.move(from, to: to)
    }
    func remove(_ url: URL) throws { try real.remove(url) }
    func trash(_ url: URL) throws -> URL? {
        if failTrash { throw FakeError(message: "no trash") }
        let dest = trashDir.appendingPathComponent(url.lastPathComponent)
        try real.move(url, to: dest)
        trashed.append(dest)
        return dest
    }
    func fileSize(_ url: URL) -> Int64? { real.fileSize(url) }
    func isWritableDirectory(_ url: URL) -> Bool { real.isWritableDirectory(url) }
}

final class InstallerTests: XCTestCase {
    let app = AppEntry(appId: "fake", bundleId: "com.exalandru.fake", displayName: "Fake App", summary: "", githubRepo: "Fake", requirements: [])
    var root: URL!
    var target: URL!      // the installed bundle
    var staging: URL!
    var trash: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("portal-inst-\(UUID().uuidString)")
        let apps = root.appendingPathComponent("Applications")
        staging = root.appendingPathComponent("staging"); trash = root.appendingPathComponent("trash")
        for d in [apps, trash!] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        target = apps.appendingPathComponent("Fake App.app")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: target.appendingPathComponent("marker"))
        addTeardownBlock { [root] in try? FileManager.default.removeItem(at: root!) }
    }

    struct Rig {
        var installer: AppInstaller
        var downloader: FakeDownloader
        var mounter: FakeMounter
        var inspector: FakeInspector
        var files: TestFiles
        var release: AppRelease
    }

    func rig(payload: Data = Data("dmg-bytes".utf8), layout: [String] = ["Fake App.app", "Applications"],
             running: Bool = false) -> Rig {
        let dl = FakeDownloader(payload), m = FakeMounter(layout: layout), i = FakeInspector(), f = TestFiles(trashDir: trash)
        let sha = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let release = AppRelease(version: "2.0.0", tag: "v2.0.0", dmgURL: URL(string: "https://github.com/exalandru/Fake/releases/download/v2.0.0/Fake-2.0.0.dmg")!,
                                 dmgName: "Fake-2.0.0.dmg", size: Int64(payload.count), sha256: sha)
        let inst = AppInstaller(downloader: dl, mounter: m, inspector: i, files: f, stagingRoot: staging, requiredTeamID: nil,
                                isRunning: { _ in running })
        return Rig(installer: inst, downloader: dl, mounter: m, inspector: i, files: f, release: release)
    }

    func marker(_ bundle: URL) -> String? { try? String(contentsOf: bundle.appendingPathComponent("marker"), encoding: .utf8) }

    func assertError(_ expected: AppInstallError, _ r: Rig, file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await r.installer.install(app: app, release: r.release, target: .replace(target))
            XCTFail("installed", file: file, line: line)
        } catch { XCTAssertEqual(error as? AppInstallError, expected, file: file, line: line) }
    }

    func assertUntouched(_ r: Rig, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(marker(target), "old", "original bundle changed", file: file, line: line)
        XCTAssertEqual(r.mounter.attached.count, r.mounter.detached.count, "detach not called for every attach", file: file, line: line)
        XCTAssertEqual(r.files.trashed, [], file: file, line: line)
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path)) ?? []
        XCTAssertEqual(leftovers, ["Fake App.app"], "staging left on the target volume", file: file, line: line)
    }

    // MARK: happy path

    func testUpdateReplacesBundleAndTrashesOld() async throws {
        let r = rig()
        let result = try await r.installer.install(app: app, release: r.release, target: .replace(target))
        XCTAssertEqual(marker(target), "new")
        XCTAssertEqual(result.installedURL, target)
        XCTAssertTrue(result.oldBundleTrashed)
        XCTAssertEqual(marker(trash.appendingPathComponent("Fake App.app")), "old")
        XCTAssertEqual(r.mounter.attached.count, 1)
        XCTAssertEqual(r.mounter.detached, r.mounter.attached)
        XCTAssertEqual((try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path)).sorted(), ["Fake App.app"])
        XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: staging.path)) ?? [], [], "staging not cleaned")
        XCTAssertEqual(r.inspector.verified.count, 2, "signature of the image copy and of the staged copy")
    }

    func testNewInstallPlacesBundleInDirectory() async throws {
        let r = rig()
        let dir = root.appendingPathComponent("Fresh"); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let result = try await r.installer.install(app: app, release: r.release, target: .new(inDirectory: dir))
        XCTAssertEqual(result.installedURL.path, dir.appendingPathComponent("Fake App.app").path)
        XCTAssertEqual(marker(result.installedURL), "new")
        XCTAssertNil(result.oldBundle)
    }

    func testNewInstallRefusesExistingDestination() async throws {
        let r = rig()
        do {
            _ = try await r.installer.install(app: app, release: r.release, target: .new(inDirectory: target.deletingLastPathComponent()))
            XCTFail()
        } catch { XCTAssertEqual(error as? AppInstallError, .targetExists(target.path)) }
        assertUntouched(r)
    }

    func testNewInstallDirectoryFallsBackWhenApplicationsNotWritable() {
        let r = rig()
        let nowhere = root.appendingPathComponent("missing")
        let home = root.appendingPathComponent("home-apps")
        XCTAssertEqual(r.installer.newInstallDirectory(applications: nowhere, userApplications: home), home)
        XCTAssertEqual(r.installer.newInstallDirectory(applications: target.deletingLastPathComponent(), userApplications: home),
                       target.deletingLastPathComponent())
    }

    // MARK: refusals

    func testBadSha256RefusedBeforeAnyMount() async throws {
        var r = rig()
        r.release.sha256 = String(repeating: "0", count: 64)
        await assertError(.digestMismatch, r)
        XCTAssertEqual(r.mounter.attached.count, 0)
        XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: staging.path)) ?? [], [], "bad download kept")
        assertUntouched(r)
    }

    func testTamperedByteRefusedBeforeAnyMount() async throws {
        let r = rig()
        var tampered = r.downloader.data
        tampered[tampered.count - 1] ^= 0x01
        r.downloader.data = tampered
        await assertError(.digestMismatch, r)
        XCTAssertEqual(r.mounter.attached.count, 0)
        assertUntouched(r)
    }

    func testWrongSizeRefusedBeforeAnyMount() async throws {
        var r = rig()
        r.release.size += 1
        await assertError(.sizeMismatch(expected: r.release.size, actual: r.release.size - 1), r)
        XCTAssertEqual(r.mounter.attached.count, 0)
    }

    func testWrongBundleIdRefused() async throws {
        let r = rig()
        r.inspector.newInfo.bundleId = "com.evil.fake"
        await assertError(.wrongBundleId(expected: "com.exalandru.fake", found: "com.evil.fake"), r)
        assertUntouched(r)
        XCTAssertEqual(r.mounter.attached.count, 1)
    }

    func testVersionNotEqualToTagRefused() async throws {
        let r = rig()
        r.inspector.newInfo.version = "2.0.1"
        await assertError(.wrongVersion(expected: "2.0.0", found: "2.0.1"), r)
        assertUntouched(r)
    }

    func testDowngradeRefused() async throws {
        let r = rig()
        r.inspector.oldInfo.version = "2.1.0"
        await assertError(.downgrade(installed: "2.1.0", offered: "2.0.0"), r)
        assertUntouched(r)
    }

    func testRcReleaseInstallsOnlyWhenTheBundleCarriesTheSameRcMarker() async throws {
        var r = rig()
        r.release.version = "2.0.0-rc.1"; r.release.tag = "v2.0.0-rc.1"
        r.inspector.newInfo.version = "2.0.0-rc.1"          // short version 2.0.0 + QuantumPrerelease rc.1
        _ = try await r.installer.install(app: app, release: r.release, target: .replace(target))
        XCTAssertEqual(marker(target), "new")
    }

    func testRcTagWithAFinalBundleOrAnotherRcRefused() async throws {
        var r = rig()
        r.release.version = "2.0.0-rc.1"; r.release.tag = "v2.0.0-rc.1"
        r.inspector.newInfo.version = "2.0.0"               // built without QuantumPrerelease
        await assertError(.wrongVersion(expected: "2.0.0-rc.1", found: "2.0.0"), r)
        r.inspector.newInfo.version = "2.0.0-rc.2"
        await assertError(.wrongVersion(expected: "2.0.0-rc.1", found: "2.0.0-rc.2"), r)
        assertUntouched(r)
    }

    func testRcDowngradeRefusedButRcToFinalAllowed() async throws {
        var r = rig()
        r.release.version = "2.0.0-rc.1"; r.release.tag = "v2.0.0-rc.1"
        r.inspector.newInfo.version = "2.0.0-rc.1"
        r.inspector.oldInfo.version = "2.0.0-rc.2"
        await assertError(.downgrade(installed: "2.0.0-rc.2", offered: "2.0.0-rc.1"), r)
        assertUntouched(r)
        let ok = rig()                                       // installed 1.0.0 -> final 2.0.0 after an rc: fine
        ok.inspector.oldInfo.version = "2.0.0-rc.3"
        _ = try await ok.installer.install(app: app, release: ok.release, target: .replace(target))
        XCTAssertEqual(marker(target), "new")
    }

    func testInvalidSignatureRefused() async throws {
        let r = rig()
        r.inspector.signatureError = .signatureInvalid("a sealed resource is missing")
        await assertError(.signatureInvalid("a sealed resource is missing"), r)
        assertUntouched(r)
    }

    func testImageWithoutOrWithSeveralAppsRefused() async throws {
        let none = rig(layout: ["Applications"])
        await assertError(.noApp, none)
        assertUntouched(none)
        let two = rig(layout: ["A.app", "B.app"])
        await assertError(.severalApps(2), two)
        assertUntouched(two)
    }

    func testMountFailureReported() async throws {
        let r = rig()
        r.mounter.failAttach = true
        await assertError(.mountFailed("fake"), r)
        assertUntouched(r)
    }

    func testRunningAppRefusedAtTheSwapAndNothingChanges() async throws {
        let r = rig(running: true)
        await assertError(.isRunning("Fake App"), r)
        assertUntouched(r)
    }

    // MARK: failure during the renames (invariant I4)

    func testFailureOfSecondRenameRestoresOriginalBundle() async throws {
        let r = rig()
        r.files.failMoveNumber = 2     // .app move #1 = old → backup, #2 = new → target
        await assertErrorKind(r)
        XCTAssertEqual(marker(target), "old", "original not restored")
        XCTAssertEqual(r.mounter.detached, r.mounter.attached)
        XCTAssertEqual(r.files.trashed, [])
        let leftovers = (try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path)).sorted()
        XCTAssertEqual(leftovers, ["Fake App.app"])
    }

    func testFailureOfFirstRenameLeavesOriginalInPlace() async throws {
        let r = rig()
        r.files.failMoveNumber = 1
        await assertErrorKind(r)
        XCTAssertEqual(marker(target), "old")
        XCTAssertEqual(r.mounter.detached, r.mounter.attached)
    }

    func testTrashFailureKeepsNewBundleAndReportsBackup() async throws {
        let r = rig()
        r.files.failTrash = true
        let result = try await r.installer.install(app: app, release: r.release, target: .replace(target))
        XCTAssertEqual(marker(target), "new")
        XCTAssertFalse(result.oldBundleTrashed)
        XCTAssertEqual(marker(try XCTUnwrap(result.oldBundle)), "old")
    }

    func assertErrorKind(_ r: Rig, file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await r.installer.install(app: app, release: r.release, target: .replace(target))
            XCTFail("installed", file: file, line: line)
        } catch {
            guard case .replaceFailed = error as? AppInstallError else { return XCTFail("\(error)", file: file, line: line) }
        }
    }

    func testDetachRunsOnEveryFailurePathAfterAttach() async throws {
        let cases: [(String, (Rig) -> Void)] = [
            ("bundle id", { $0.inspector.newInfo.bundleId = "x" }),
            ("version", { $0.inspector.newInfo.version = "9.9.9" }),
            ("signature", { $0.inspector.signatureError = .signatureInvalid("x") }),
            ("downgrade", { $0.inspector.oldInfo.version = "3.0.0" }),
            ("rename 1", { $0.files.failMoveNumber = 1 }),
            ("rename 2", { $0.files.failMoveNumber = 2 }),
            ("running", { _ in }),
        ]
        for (name, setup) in cases {
            let r = rig(running: name == "running")
            setup(r)
            do { _ = try await r.installer.install(app: app, release: r.release, target: .replace(target)); XCTFail("\(name) installed") } catch {}
            XCTAssertEqual(r.mounter.attached.count, 1, name)
            XCTAssertEqual(r.mounter.detached, r.mounter.attached, "\(name): detach missing")
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            try Data("old".utf8).write(to: target.appendingPathComponent("marker"))
        }
    }
}
