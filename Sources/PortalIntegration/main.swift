// Real-network acceptance of P2 against the store named by QP_STORE_ROOT (required). Usage: PortalIntegration <1|2|3|4|status>
// 1 realesrgan-x4plus for qis (+ qu)   2 seedvr2-3b q4 for qu, cancel at ~30 %, Get again (resume)
// 3 verify(), switch seedvr2-3b q4 → q6   4 remove seedvr2-3b
import AppKit
import Foundation
import PortalCore
import QuantumStore

setvbuf(stdout, nil, _IOLBF, 0)
let started = Date()
func log(_ s: String) { print(String(format: "[%7.1fs] ", Date().timeIntervalSince(started)) + s) }
func gb(_ b: Int64) -> String { String(format: "%.3f GB (%lld B)", Double(b) / 1e9, b) }

final class Log: BlobTransport, @unchecked Sendable {
    private let inner = URLSessionTransport()
    private let lock = NSLock()
    private var records: [String] = []
    func fetch(_ url: URL, from offset: Int64) async throws -> TransportResponse {
        let r = try await inner.fetch(url, from: offset)
        let line = "GET \(url.lastPathComponent) Range: bytes=\(offset)- → startOffset=\(r.startOffset) total=\(r.totalLength.map(String.init) ?? "?")"
        note(line)
        return r
    }
    private func note(_ line: String) { lock.lock(); records.append(line); lock.unlock(); log(line) }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return records }
}

final class Box: @unchecked Sendable { var task: Task<Void, Never>?; var cancelled = false }

// The scenarios install and delete models: they run only against a store named explicitly, never the per-user default.
guard let explicitRoot = ProcessInfo.processInfo.environment[StoreLocation.environmentKey], !explicitRoot.isEmpty else {
    FileHandle.standardError.write(Data("PortalIntegration needs \(StoreLocation.environmentKey) set to a scratch store; it never uses the default store.\n".utf8))
    exit(2)
}
let root = StoreLocation.resolve()
let store = ModelStore(layout: StoreLayout(root: root), bundleId: "com.exalandru.portal.integration")
let apps = try AppsCatalogue.bundled()
let transport = Log()
let accept: @Sendable (LicensePrompt) async -> Bool = { p in log("license prompt for \(p.modelId): declining"); return false }

func installedBytes() async throws -> (total: Int64, perVariant: [String: Int64], blobs: [InstalledBlobs]) {
    let installs = try await store.installs()
    let blobs = InstalledBlobs.load(layout: store.layout, installs: installs)
    return (StorageMath.breakdown(installed: blobs, apps: apps).totalBytes,
            Dictionary(uniqueKeysWithValues: blobs.map { ("\($0.modelId)/\($0.variant.rawValue)", $0.bytes) }), blobs)
}
func diskBytes() -> Int64 {
    var n: Int64 = 0
    for dir in [store.layout.blobsDir, store.layout.tmpDir] {
        if let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) {
            for case let u as URL in e { let v = try? u.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]); if v?.isRegularFile == true { n += Int64(v?.fileSize ?? 0) } }
        }
    }
    return n
}
func partBytes() -> [String: Int64] {
    var out: [String: Int64] = [:]
    for n in (try? FileManager.default.contentsOfDirectory(atPath: store.layout.tmpDir.path)) ?? [] where n.hasSuffix(".part") {
        let a = try? FileManager.default.attributesOfItem(atPath: store.layout.tmpDir.appendingPathComponent(n).path)
        out[String(n.prefix(12))] = (a?[.size] as? NSNumber)?.int64Value
    }
    return out
}

func entry(_ id: String) async throws -> CatalogueEntry {
    guard let c = try await CatalogueClient().cached(store: store), let e = c.models.first(where: { $0.modelId == id })
    else { fatalError("no catalogue entry \(id)") }
    return e
}

func progressPrinter() -> @Sendable (InstallProgress) -> Void {
    let last = Throttle(); 
    return { p in if last.pass() { log("progress \(p.modelId)/\(p.variant.rawValue) \(Int(Double(p.bytesDone) / Double(max(p.bytesTotal, 1)) * 100)) % (\(p.bytesDone)/\(p.bytesTotal)) \(p.path)") } }
}
final class Throttle: @unchecked Sendable {
    private let lock = NSLock(); private var t: UInt64 = 0
    func pass() -> Bool { lock.lock(); defer { lock.unlock() }; let n = DispatchTime.now().uptimeNanoseconds; if n &- t > 5_000_000_000 { t = n; return true }; return false }
}

enum PortalIntegrationDisk {
    static func bytes(_ dirs: [URL]) -> Int64 {
        var n: Int64 = 0
        for dir in dirs { if let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) {
            for case let u as URL in e { let v = try? u.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]); if v?.isRegularFile == true { n += Int64(v?.fileSize ?? 0) } } } }
        return n
    }
}

let step = CommandLine.arguments.dropFirst().first ?? "status"
try await store.open()
log("store \(root.path)  free: \(((try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage).map(gb) ?? "?")")

switch step {
case "refresh":
    let c = try await CatalogueClient().refresh(store: store, transport: transport)
    log("catalogue sequence \(c.sequence), \(c.models.count) models")

case "bench":
    // P3 throughput witness: run with QP_STORE_ROOT=/Volumes/Media/QuantumStore-bench (fresh store, deleted afterwards).
    let c = try await CatalogueClient().refresh(store: store, transport: transport)
    log("catalogue sequence \(c.sequence)")
    let e = try await entry("seedvr2-3b")
    let total = e.variants["q4"]?.totalBytes ?? 0
    let t0 = Date()
    let o = try await ModelOperations.get(store: store, entry: e, variant: .q4, holders: [AppHolder(app: "com.exalandru.qu", minRelease: 1)], transport: transport, acceptLicense: accept, progress: progressPrinter())
    let dt = Date().timeIntervalSince(t0)
    log("BENCH outcome \(o) bytes \(total) in \(String(format: "%.2f", dt)) s = \(String(format: "%.1f", Double(total) / dt / 1e6)) MB/s")

case "move":
    // P3 Move Store round trip: blobs → QuantumStore-moved → back to the store root, verify() after each leg.
    let moved = URL(fileURLWithPath: root.path + "-moved", isDirectory: true)
    func leg(_ name: String, to target: URL) async throws {
        let l = store.layout
        let bytes = PortalIntegrationDisk.bytes([l.blobsDir, l.tmpDir])
        let check = MoveStoreCheck.assess(bytesToCopy: bytes, targetFree: VolumeInfo.read(at: target.deletingLastPathComponent()).freeBytes, sameLocation: false)
        log("\(name): to copy \(gb(bytes)); check \(check)")
        guard check.allowed else { fatalError("refused: \(check.refusal() ?? "")") }
        let t0 = Date()
        try await store.relocateBlobs(to: target)
        let v = try await store.verify()
        log("\(name): done in \(String(format: "%.2f", Date().timeIntervalSince(t0))) s; blobRoot \(store.layout.blobRoot.path); verify checked=\(v.checkedBlobs) corrupt=\(v.corruptBlobs.count) removedManifests=\(v.removedManifests.count)")
        log("\(name): blobs now at new root: \(FileManager.default.fileExists(atPath: store.layout.blobsDir.path)); old blobs dir exists: \(FileManager.default.fileExists(atPath: root.appendingPathComponent("blobs").path)); moved dir exists: \(FileManager.default.fileExists(atPath: moved.path))")
    }
    try await leg("out", to: moved)
    try await leg("back", to: root)
    // The moved directory is empty now; remove it (the store does not delete the folder it was given).
    let left = (try? FileManager.default.contentsOfDirectory(atPath: moved.path)) ?? []
    log("moved dir content after return: \(left)")
    if left.isEmpty { try? FileManager.default.removeItem(at: moved) }
    log("moved dir exists after cleanup: \(FileManager.default.fileExists(atPath: moved.path))")

case "1":
    let e = try await entry("realesrgan-x4plus")
    let holders = ModelOperations.holders(modelId: e.modelId, apps: apps, fallbackApp: "com.exalandru.portal")
    log("holders: \(holders.map(\.app))")
    let t0 = Date()
    let o = try await ModelOperations.get(store: store, entry: e, variant: .native, holders: holders, transport: transport, acceptLicense: accept, progress: progressPrinter())
    let installs = try await store.installs()
    log("outcome \(o) in \(String(format: "%.1f", Date().timeIntervalSince(t0))) s; requirements: \(installs.requirements.map { "\($0.app)/\($0.modelId)/\($0.variant.rawValue)" })")
    let b = try await installedBytes()
    log("installed bytes \(gb(b.total)); catalogue totalBytes \(e.variants["native"]?.totalBytes ?? -1)")

case "2":
    let e = try await entry("seedvr2-3b")
    let holders = [AppHolder(app: "com.exalandru.qu", minRelease: 1)]
    let total = e.variants["q4"]?.totalBytes ?? 0
    log("seedvr2-3b q4 catalogue totalBytes \(gb(total))")
    let box = Box()
    let t0 = Date()
    let p = progressPrinter()
    box.task = Task {
        do {
            _ = try await ModelOperations.get(store: store, entry: e, variant: .q4, holders: holders, transport: transport, acceptLicense: accept) { pr in
                p(pr)
                if !box.cancelled, Double(pr.bytesDone) >= 0.30 * Double(pr.bytesTotal) {
                    box.cancelled = true
                    log("CANCEL at \(pr.bytesDone)/\(pr.bytesTotal) (\(Int(Double(pr.bytesDone) / Double(pr.bytesTotal) * 100)) %)")
                    box.task?.cancel()
                }
            }
            log("first run finished WITHOUT cancel (unexpected)")
        } catch is CancellationError { log("first run ended: CancellationError") }
        catch { log("first run ended: \(error)") }
    }
    await box.task?.value
    log("after cancel: .part files \(partBytes()), installed models: \((try await store.installs()).installed.map(\.modelId))")
    let callsBefore = transport.all.count
    log("--- Get again (resume) ---")
    let t1 = Date()
    let o = try await ModelOperations.get(store: store, entry: e, variant: .q4, holders: holders, transport: transport, acceptLicense: accept, progress: progressPrinter())
    let resumed = transport.all.dropFirst(callsBefore)
    log("resume outcome \(o) in \(String(format: "%.1f", Date().timeIntervalSince(t1))) s (first run \(String(format: "%.1f", t1.timeIntervalSince(t0))) s)")
    log("resume requests:"); for r in resumed { log("  \(r)") }
    let b = try await installedBytes()
    log("installed bytes now \(gb(b.total)); perVariant \(b.perVariant); .part left: \(partBytes())")

case "3":
    let e = try await entry("seedvr2-3b")
    let vr = try await store.verify()
    log("verify(): checkedBlobs=\(vr.checkedBlobs) corrupt=\(vr.corruptBlobs.count) removedManifests=\(vr.removedManifests)")
    let before = try await installedBytes()
    let diskBefore = diskBytes()
    log("BEFORE switch: installed distinct bytes \(gb(before.total)); disk(blobs+tmp) \(gb(diskBefore)); variants \(before.perVariant.keys.sorted())")
    final class Samples: @unchecked Sendable { var seen: [String] = []; var peak: Int64 = 0; var stop = false }
    let samples = Samples()
    let sampler = Task {
        while !Task.isCancelled && !samples.stop {
            if let i = try? await store.installs() {
                let inst = i.installed.filter { $0.modelId == "seedvr2-3b" }.map(\.variant.rawValue).sorted().joined(separator: "+")
                let reqs = Set(i.requirements.filter { $0.modelId == "seedvr2-3b" }.map(\.variant.rawValue)).sorted().joined(separator: "+")
                let s = "installed[\(inst)] requirements[\(reqs)]"
                if samples.seen.last != s { samples.seen.append(s); log("state: \(s)") }
            }
            samples.peak = max(samples.peak, diskBytes())
            try? await Task.sleep(for: .milliseconds(150))
        }
    }
    let t0 = Date()
    let r = try await ModelOperations.changeVariant(store: store, entry: e, from: .q4, to: .q6, transport: transport, acceptLicense: accept, progress: progressPrinter())
    samples.stop = true; sampler.cancel()
    log("changeVariant outcome \(r.outcome) in \(String(format: "%.1f", Date().timeIntervalSince(t0))) s; GC removedBlobBytes \(gb(r.gc?.removedBlobBytes ?? 0)) removedManifests \(r.gc?.removedManifests ?? [])")
    let after = try await installedBytes()
    log("AFTER switch: installed distinct bytes \(gb(after.total)); disk \(gb(diskBytes())); peak disk during switch \(gb(samples.peak)); variants \(after.perVariant.keys.sorted())")
    log("observed state sequence: \(samples.seen)")
    let vr2 = try await store.verify()
    log("verify() after: checkedBlobs=\(vr2.checkedBlobs) corrupt=\(vr2.corruptBlobs.count)")

case "4":
    let installs = try await store.installs()
    let blobs = InstalledBlobs.load(layout: store.layout, installs: installs)
    guard let plan = RemovalPlan.make(modelId: "seedvr2-3b", installs: installs, installed: blobs,
                                          installedBundleIds: Set(apps.apps.map(\.bundleId)), names: ModelUsage.names(apps: apps)) else { fatalError("not installed") }
    log("SHEET: variants \(plan.variants.map(\.rawValue)), \"\(plan.usageSentence)\", bytes freed \(gb(plan.bytesFreed)) (\(Library.formatBytes(plan.bytesFreed)))")
    let usedBefore = try await installedBytes().total, diskBefore = diskBytes()
    let o = try await ModelOperations.remove(store: store, plan: plan)
    log("GC removedBlobBytes \(gb(o.gc.removedBlobBytes)) blobs \(o.gc.removedBlobCount) manifests \(o.gc.removedManifests) heldBy \(o.heldBy)")
    log("sheet figure == freed: \(plan.bytesFreed == o.gc.removedBlobBytes)")
    let usedAfter = try await installedBytes().total
    log("installed bytes \(gb(usedBefore)) → \(gb(usedAfter)); disk \(gb(diskBefore)) → \(gb(diskBytes()))")

case "releases":
    // Release status of all six apps as the Portal sees them (real GitHub, fresh temp cache).
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("p4-rel-\(UUID().uuidString)")
    let client = ReleaseClient(cacheDir: tmp, userAgent: "integration")
    for app in apps.apps {
        let r = await client.latest(repo: app.githubRepo, force: true)
        let installed = WorkspaceAppLocator().locate(bundleId: app.bundleId)?.version ?? "-"
        switch r {
        case .release(let rel): log("\(app.appId): release \(rel.version) tag \(rel.tag) \(rel.dmgName) \(rel.size) B sha256 \(rel.sha256.prefix(12))… installed \(installed)")
        default: log("\(app.appId): \(r) installed \(installed)")
        }
    }
    // second round: the conditional request must come back 304 (cache) with the same answer
    let again = await client.latest(repo: apps.apps[0].githubRepo, force: true)
    log("second explicit check of \(apps.apps[0].appId): \(again.release?.version ?? "\(again)")")
    try? FileManager.default.removeItem(at: tmp)

case "dmg":
    // Real-dmg install into a temp target: build a tiny ad-hoc signed app, hdiutil create, install over an older one.
    func sh(_ launch: String, _ args: [String], cwd: URL? = nil) throws -> String {
        let p = Process(); p.executableURL = URL(fileURLWithPath: launch); p.arguments = args; p.currentDirectoryURL = cwd
        let o = Pipe(); p.standardOutput = o; p.standardError = o
        try p.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        let t = String(data: d, encoding: .utf8) ?? ""
        guard p.terminationStatus == 0 else { fatalError("\(launch) \(args) failed: \(t)") }
        return t
    }
    struct LocalDownloader: DMGDownloading {
        let source: URL
        func download(_ url: URL, to part: URL, expectedSize: Int64, progress: @Sendable (Int64, Int64) -> Void) async throws {
            try? FileManager.default.removeItem(at: part)
            try FileManager.default.copyItem(at: source, to: part)
            progress(expectedSize, expectedSize)
        }
    }
    let work = FileManager.default.temporaryDirectory.appendingPathComponent("p4-dmg-\(UUID().uuidString)", isDirectory: true)
    let fm = FileManager.default
    try fm.createDirectory(at: work, withIntermediateDirectories: true)
    func makeApp(at dir: URL, version: String, payload: String) throws -> URL {
        let app = dir.appendingPathComponent("Tiny App.app")
        try fm.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        try fm.createDirectory(at: app.appendingPathComponent("Contents/Resources"), withIntermediateDirectories: true)
        let c = dir.appendingPathComponent("t.c"); try "int main(void){return 0;}\n".write(to: c, atomically: true, encoding: .utf8)
        _ = try sh("/usr/bin/cc", ["-o", app.appendingPathComponent("Contents/MacOS/Tiny").path, c.path])
        try fm.removeItem(at: c)
        try payload.write(to: app.appendingPathComponent("Contents/Resources/payload.txt"), atomically: true, encoding: .utf8)
        let plist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict><key>CFBundleIdentifier</key><string>com.exalandru.tiny</string><key>CFBundleExecutable</key><string>Tiny</string><key>CFBundleName</key><string>Tiny App</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>\(version)</string><key>CFBundleVersion</key><string>\(version)</string></dict></plist>"
        try plist.write(to: app.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)
        _ = try sh("/usr/bin/codesign", ["--force", "-s", "-", app.path])
        return app
    }
    func makeDMG(version: String, payload: String, name: String, breakSignature: Bool = false) throws -> URL {
        let src = work.appendingPathComponent("src-\(name)", isDirectory: true)
        try fm.createDirectory(at: src, withIntermediateDirectories: true)
        let app = try makeApp(at: src, version: version, payload: payload)
        if breakSignature { try "tampered after signing".write(to: app.appendingPathComponent("Contents/Resources/payload.txt"), atomically: true, encoding: .utf8) }
        try fm.createSymbolicLink(at: src.appendingPathComponent("Applications"), withDestinationURL: URL(fileURLWithPath: "/Applications"))
        let dmg = work.appendingPathComponent("\(name).dmg")
        _ = try sh("/usr/bin/hdiutil", ["create", "-quiet", "-volname", "Tiny \(version)", "-srcfolder", src.path, "-format", "UDZO", dmg.path])
        return dmg
    }
    let fakeApp = AppEntry(appId: "tiny", bundleId: "com.exalandru.tiny", displayName: "Tiny App", summary: "", githubRepo: "Tiny", requirements: [])
    func release(for dmg: URL, version: String) throws -> AppRelease {
        let size = (try fm.attributesOfItem(atPath: dmg.path)[.size] as! NSNumber).int64Value
        return AppRelease(version: version, tag: "v\(version)", dmgURL: URL(string: "https://github.com/exalandru/Tiny/releases/download/v\(version)/\(dmg.lastPathComponent)")!,
                          dmgName: dmg.lastPathComponent, size: size, sha256: try AppInstaller.sha256(of: dmg))
    }
    // installed old version 0.9.0
    let applications = work.appendingPathComponent("Applications", isDirectory: true)
    try fm.createDirectory(at: applications, withIntermediateDirectories: true)
    let oldSrc = work.appendingPathComponent("old", isDirectory: true); try fm.createDirectory(at: oldSrc, withIntermediateDirectories: true)
    let oldApp = try makeApp(at: oldSrc, version: "0.9.0", payload: "old payload")
    let target = applications.appendingPathComponent("Tiny App.app")
    try fm.moveItem(at: oldApp, to: target)
    let staging = work.appendingPathComponent("staging", isDirectory: true)
    func installer(_ dmg: URL) -> AppInstaller { AppInstaller(downloader: LocalDownloader(source: dmg), stagingRoot: staging) }

    let good = try makeDMG(version: "1.0.0", payload: "new payload", name: "good")
    let rel = try release(for: good, version: "1.0.0")
    log("built \(good.lastPathComponent) \(rel.size) B sha256 \(rel.sha256.prefix(16))…; installed 0.9.0 at \(target.path)")
    let result = try await installer(good).install(app: fakeApp, release: rel, target: .replace(target))
    let info = SecurityBundleInspector().info(of: target)
    let payload = try String(contentsOf: target.appendingPathComponent("Contents/Resources/payload.txt"), encoding: .utf8)
    log("INSTALL ok: version \(info.version ?? "?") payload '\(payload)' trashed=\(result.oldBundleTrashed) old at \(result.oldBundle?.path ?? "-")")
    try SecurityBundleInspector().verifySignature(of: target, teamID: nil)
    log("signature of installed bundle valid; codesign --verify: \(try sh("/usr/bin/codesign", ["--verify", "--strict", "--verbose=2", target.path]).replacingOccurrences(of: "\n", with: " | "))")
    if let old = result.oldBundle, result.oldBundleTrashed {
        let oldPayload = try? String(contentsOf: old.appendingPathComponent("Contents/Resources/payload.txt"), encoding: .utf8)
        let oldVersion = SecurityBundleInspector().info(of: old).version
        log("backup in Trash: \(old.path) version \(oldVersion ?? "?") payload '\(oldPayload ?? "unreadable")'")
        try? fm.removeItem(at: old)   // test leftover only (our own temp app)
    }
    log("mounts left: \(try sh("/sbin/mount", []).split(separator: "\n").filter { $0.contains("p4-dmg-") }.count)")

    // tamper one byte of the image: refused (digest), target untouched
    var bytes = try Data(contentsOf: good)
    bytes[bytes.count / 2] ^= 0x01
    let tampered = work.appendingPathComponent("tampered.dmg"); try bytes.write(to: tampered)
    do { _ = try await installer(tampered).install(app: fakeApp, release: rel, target: .replace(target)); log("TAMPER: INSTALLED (BUG)") }
    catch { log("TAMPER one byte → refused: \(error)") }
    log("target still version \(SecurityBundleInspector().info(of: target).version ?? "?")")

    // image with a valid digest but a broken signature: refused (signature)
    let broken = try makeDMG(version: "1.1.0", payload: "x", name: "broken", breakSignature: true)
    let brel = try release(for: broken, version: "1.1.0")
    do { _ = try await installer(broken).install(app: fakeApp, release: brel, target: .replace(target)); log("BROKEN SIGNATURE: INSTALLED (BUG)") }
    catch { log("BROKEN SIGNATURE (digest ok) → refused: \(error)") }
    log("target still version \(SecurityBundleInspector().info(of: target).version ?? "?"); staging left: \((try? fm.contentsOfDirectory(atPath: staging.path)) ?? [])")
    log("applications dir: \(try fm.contentsOfDirectory(atPath: applications.path))")
    try? fm.removeItem(at: work)

case "qmc":
    // Real update of Quantum Music Composer in /Applications through the PortalCore path.
    let qmc = apps.apps.first { $0.appId == "qmc" }!
    if !NSRunningApplication.runningApplications(withBundleIdentifier: qmc.bundleId).isEmpty { log("STOP: Quantum Music Composer is running"); exit(2) }
    guard let have = WorkspaceAppLocator().locate(bundleId: qmc.bundleId) else { log("STOP: QMC not installed"); exit(2) }
    log("installed: \(have.url.path) version \(have.version ?? "?")")
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("p4-rel-\(UUID().uuidString)")
    guard case .release(let rel) = await ReleaseClient(cacheDir: tmp, userAgent: "integration").latest(repo: qmc.githubRepo, force: true) else { log("STOP: no installable release"); exit(2) }
    log("release \(rel.version) \(rel.dmgName) \(rel.size) B sha256 \(rel.sha256)")
    let t0 = Date()
    let result = try await AppInstaller(downloader: URLSessionDMGDownloader()).install(app: qmc, release: rel, target: .replace(have.url)) { p in
        if p.stage != .downloading { log("stage \(p.stage)") }
    }
    log("DONE in \(String(format: "%.1f", Date().timeIntervalSince(t0))) s: installed \(result.installedURL.path) version \(result.version); old bundle trashed=\(result.oldBundleTrashed) at \(result.oldBundle?.path ?? "-")")
    try? FileManager.default.removeItem(at: tmp)

default:
    let b = try await installedBytes()
    let i = try await store.installs()
    log("installed \(b.perVariant); requirements \(i.requirements.map { "\($0.app)/\($0.modelId)/\($0.variant.rawValue)" }); disk \(gb(diskBytes())); parts \(partBytes())")
}
