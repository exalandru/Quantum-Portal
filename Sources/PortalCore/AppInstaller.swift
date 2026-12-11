import AppKit
import CryptoKit
import Foundation
import Security

// MARK: - Effects behind protocols (tests use fakes)

public protocol DMGDownloading: Sendable {
    /// Downloads `url` into `part`, resuming when `part` already holds a prefix. `progress(done, total)`.
    func download(_ url: URL, to part: URL, expectedSize: Int64, progress: @Sendable (Int64, Int64) -> Void) async throws
}

public protocol ImageMounting: Sendable {
    func attach(_ dmg: URL, at mountPoint: URL) throws
    func detach(_ mountPoint: URL) throws
}

public struct BundleInfo: Sendable, Equatable {
    public var bundleId: String?
    public var version: String?
    public init(bundleId: String?, version: String?) { self.bundleId = bundleId; self.version = version }
}

public protocol BundleInspecting: Sendable {
    func info(of app: URL) -> BundleInfo
    /// Throws `AppInstallError.signatureInvalid` unless the signature is valid (and, with `teamID`, from that team).
    func verifySignature(of app: URL, teamID: String?) throws
}

public protocol FileOperating: Sendable {
    func exists(_ url: URL) -> Bool
    func makeDirectory(_ url: URL) throws
    func list(_ dir: URL) throws -> [URL]
    func copyBundle(_ from: URL, to: URL) throws
    func move(_ from: URL, to: URL) throws
    func remove(_ url: URL) throws
    /// Moves to the Trash; returns where it ended up when known.
    func trash(_ url: URL) throws -> URL?
    func fileSize(_ url: URL) -> Int64?
    func isWritableDirectory(_ url: URL) -> Bool
}

// MARK: - Errors

public enum AppInstallError: Error, Equatable, Sendable, LocalizedError {
    case sizeMismatch(expected: Int64, actual: Int64)
    case digestMismatch
    case mountFailed(String)
    case noApp
    case severalApps(Int)
    case wrongBundleId(expected: String, found: String?)
    case wrongVersion(expected: String, found: String?)
    case signatureInvalid(String)
    case downgrade(installed: String, offered: String)
    case isRunning(String)
    case targetExists(String)
    case replaceFailed(String)
    case targetNotWritable(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .sizeMismatch(let e, let a): return "The download has \(a) bytes, expected \(e)."
        case .digestMismatch: return "The download does not match its published checksum, so it was discarded."
        case .mountFailed(let m): return "The disk image could not be opened: \(m)"
        case .noApp: return "The disk image contains no app."
        case .severalApps(let n): return "The disk image contains \(n) apps; expected exactly one."
        case .wrongBundleId(let e, let f): return "The app in the disk image is \(f ?? "unnamed"), expected \(e)."
        case .wrongVersion(let e, let f): return "The app in the disk image is version \(f ?? "unknown"), expected \(e)."
        case .signatureInvalid(let m): return "The app's signature is not valid: \(m)"
        case .downgrade(let i, let o): return "Version \(AppVersion.label(o)) is older than the installed \(AppVersion.label(i)); not installing."
        case .isRunning(let n): return "\(n) is still running."
        case .targetExists(let p): return "\(p) already exists."
        case .replaceFailed(let m): return "The app could not be replaced (the old version was kept): \(m)"
        case .targetNotWritable(let p): return "Cannot write to \(p)."
        case .cancelled: return "Cancelled."
        }
    }
}

public enum InstallStage: Sendable, Equatable { case downloading, verifying, copying, replacing }

public struct InstallProgress2: Sendable, Equatable {
    public var stage: InstallStage
    public var done: Int64
    public var total: Int64
}

public enum InstallTarget: Sendable, Equatable {
    /// Replace the bundle at this path.
    case replace(URL)
    /// New install into this directory, named like the app in the image.
    case new(inDirectory: URL)
}

public struct InstallResult: Sendable, Equatable {
    public var installedURL: URL
    /// Where the old bundle went (its place in the Trash); nil on a new install, or the backup's staging path when it could not be trashed.
    public var oldBundle: URL?
    public var oldBundleTrashed: Bool
    public var version: String
}

// MARK: - Installer

public struct AppInstaller: Sendable {
    public let downloader: any DMGDownloading
    public let mounter: any ImageMounting
    public let inspector: any BundleInspecting
    public let files: any FileOperating
    public let stagingRoot: URL
    public let requiredTeamID: String?
    /// True when a process of this bundle id is running.
    public let isRunning: @Sendable (String) -> Bool

    public init(downloader: any DMGDownloading, mounter: any ImageMounting = HdiutilMounter(),
                inspector: any BundleInspecting = SecurityBundleInspector(), files: any FileOperating = SystemFiles(),
                stagingRoot: URL = AppInstaller.defaultStagingRoot(), requiredTeamID: String? = AppsCatalogue.requiredTeamID,
                isRunning: @escaping @Sendable (String) -> Bool = AppInstaller.workspaceIsRunning) {
        self.downloader = downloader; self.mounter = mounter; self.inspector = inspector; self.files = files
        self.stagingRoot = stagingRoot; self.requiredTeamID = requiredTeamID; self.isRunning = isRunning
    }

    /// `~/Library/Application Support/com.exalandru.portal/staging/`
    public static func defaultStagingRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("com.exalandru.portal/staging", isDirectory: true)
    }

    public static let workspaceIsRunning: @Sendable (String) -> Bool = { id in
        !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    }

    /// New install → `/Applications`, or `~/Applications` when that is not writable.
    public func newInstallDirectory(applications: URL = URL(fileURLWithPath: "/Applications", isDirectory: true),
                                    userApplications: URL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications", isDirectory: true)) -> URL {
        files.isWritableDirectory(applications) ? applications : userApplications
    }

    /// Download → verify → mount → check → copy → detach → replace → trash the old bundle (spec §3.4).
    public func install(app: AppEntry, release: AppRelease, target: InstallTarget,
                        progress: @escaping @Sendable (InstallProgress2) -> Void = { _ in }) async throws -> InstallResult {
        // 1. Download and check size + sha256 before anything is mounted.
        try files.makeDirectory(stagingRoot)
        let part = stagingRoot.appendingPathComponent("\(release.dmgName).part")
        try await downloader.download(release.dmgURL, to: part, expectedSize: release.size) {
            progress(InstallProgress2(stage: .downloading, done: $0, total: $1))
        }
        try Task.checkCancellation()
        progress(InstallProgress2(stage: .verifying, done: 0, total: 0))
        let actualSize = files.fileSize(part) ?? -1
        guard actualSize == release.size else {
            try? files.remove(part)
            throw AppInstallError.sizeMismatch(expected: release.size, actual: actualSize)
        }
        guard (try? Self.sha256(of: part)) == release.sha256 else {
            try? files.remove(part)
            throw AppInstallError.digestMismatch
        }
        let dmg = stagingRoot.appendingPathComponent(release.dmgName)
        try? files.remove(dmg)
        try files.move(part, to: dmg)
        defer { try? files.remove(dmg) }

        // 2. Mount, check the single bundle, copy it to the target volume, detach (always).
        let mount = stagingRoot.appendingPathComponent("mnt-\(UUID().uuidString)", isDirectory: true)
        try files.makeDirectory(mount)
        do { try mounter.attach(dmg, at: mount) } catch {
            try? files.remove(mount)
            throw error as? AppInstallError ?? AppInstallError.mountFailed("\(error)")
        }
        var staged: Staged
        do {
            defer { try? mounter.detach(mount); try? files.remove(mount) }
            staged = try await stage(from: mount, app: app, release: release, target: target, progress: progress)
        }
        // 3. Replace by renames on the target volume.
        do {
            return try replace(staged: &staged, app: app, version: release.version)
        } catch {
            // Never delete the staging dir while it may hold the only copy of the old bundle.
            if !staged.replacing || files.exists(staged.destination) { try? files.remove(staged.dir) }
            throw error
        }
    }

    struct Staged {
        var dir: URL            // <target dir>/.QuantumPortal-<uuid>
        var newBundle: URL      // dir/new/<Name>.app
        var destination: URL
        var replacing: Bool
    }

    private func stage(from mount: URL, app: AppEntry, release: AppRelease, target: InstallTarget,
                       progress: @Sendable (InstallProgress2) -> Void) async throws -> Staged {
        let apps = try files.list(mount).filter { $0.pathExtension == "app" && !$0.lastPathComponent.hasPrefix(".") }
        guard !apps.isEmpty else { throw AppInstallError.noApp }
        guard apps.count == 1 else { throw AppInstallError.severalApps(apps.count) }
        let source = apps[0]
        let found = inspector.info(of: source)
        guard found.bundleId == app.bundleId else { throw AppInstallError.wrongBundleId(expected: app.bundleId, found: found.bundleId) }
        guard let v = found.version.flatMap(AppVersion.init), let want = AppVersion(release.version), v == want else {
            throw AppInstallError.wrongVersion(expected: release.version, found: found.version)
        }
        try inspector.verifySignature(of: source, teamID: requiredTeamID)

        let destination: URL, replacing: Bool
        switch target {
        case .replace(let url):
            destination = url
            replacing = files.exists(url)
            if replacing, let have = inspector.info(of: url).version.flatMap(AppVersion.init), have > want {
                throw AppInstallError.downgrade(installed: have.description, offered: release.version)
            }
        case .new(let dir):
            destination = dir.appendingPathComponent(source.lastPathComponent)
            replacing = false
            guard !files.exists(destination) else { throw AppInstallError.targetExists(destination.path) }
        }
        let parent = destination.deletingLastPathComponent()
        guard files.isWritableDirectory(parent) else { throw AppInstallError.targetNotWritable(parent.path) }
        try Task.checkCancellation()

        let dir = parent.appendingPathComponent(".QuantumPortal-\(UUID().uuidString)", isDirectory: true)
        let newDir = dir.appendingPathComponent("new", isDirectory: true)
        try files.makeDirectory(newDir)
        let copy = newDir.appendingPathComponent(destination.lastPathComponent)
        progress(InstallProgress2(stage: .copying, done: 0, total: 0))
        do {
            try files.copyBundle(source, to: copy)
            // The copy is what runs: check it again.
            let c = inspector.info(of: copy)
            guard c.bundleId == app.bundleId, c.version.flatMap(AppVersion.init) == want else {
                throw AppInstallError.wrongVersion(expected: release.version, found: c.version)
            }
            try inspector.verifySignature(of: copy, teamID: requiredTeamID)
        } catch {
            try? files.remove(dir)
            throw error
        }
        return Staged(dir: dir, newBundle: copy, destination: destination, replacing: replacing)
    }

    private func replace(staged: inout Staged, app: AppEntry, version: String) throws -> InstallResult {
        // The app must not run while its bundle is swapped.
        if isRunning(app.bundleId) { throw AppInstallError.isRunning(app.displayName) }
        let backup = staged.dir.appendingPathComponent("old", isDirectory: true).appendingPathComponent(staged.destination.lastPathComponent)
        if staged.replacing {
            try files.makeDirectory(backup.deletingLastPathComponent())
            do { try files.move(staged.destination, to: backup) } catch {
                throw AppInstallError.replaceFailed("\(error)")
            }
            do { try files.move(staged.newBundle, to: staged.destination) } catch {
                do { try files.move(backup, to: staged.destination) } catch let restore {
                    throw AppInstallError.replaceFailed("\(error); the old version is at \(backup.path): \(restore)")
                }
                throw AppInstallError.replaceFailed("\(error)")
            }
            // The new bundle is in place: the backup goes to the Trash.
            do {
                let inTrash = try files.trash(backup)
                try? files.remove(staged.dir)
                return InstallResult(installedURL: staged.destination, oldBundle: inTrash ?? backup, oldBundleTrashed: true, version: version)
            } catch {
                return InstallResult(installedURL: staged.destination, oldBundle: backup, oldBundleTrashed: false, version: version)
            }
        } else {
            do { try files.move(staged.newBundle, to: staged.destination) } catch { throw AppInstallError.replaceFailed("\(error)") }
            try? files.remove(staged.dir)
            return InstallResult(installedURL: staged.destination, oldBundle: nil, oldBundleTrashed: false, version: version)
        }
    }

    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Production effects

public struct SystemFiles: FileOperating {
    public init() {}
    public func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
    public func makeDirectory(_ url: URL) throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    public func list(_ dir: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
    }
    /// `ditto` keeps symlinks, permissions, extended attributes and resource forks of a bundle.
    public func copyBundle(_ from: URL, to: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = [from.path, to.path]
        let err = Pipe()
        p.standardError = err
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            let text = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw AppInstallError.replaceFailed("ditto failed: \(text.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }
    public func move(_ from: URL, to: URL) throws { try FileManager.default.moveItem(at: from, to: to) }
    public func remove(_ url: URL) throws { try FileManager.default.removeItem(at: url) }
    public func trash(_ url: URL) throws -> URL? {
        var result: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &result)
        return result as URL?
    }
    public func fileSize(_ url: URL) -> Int64? {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value
    }
    public func isWritableDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
            && FileManager.default.isWritableFile(atPath: url.path)
    }
}

public struct HdiutilMounter: ImageMounting {
    public init() {}

    static func run(_ args: [String]) throws -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out; p.standardError = out
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    public func attach(_ dmg: URL, at mountPoint: URL) throws {
        let (status, text) = try Self.run(["attach", "-nobrowse", "-readonly", "-noautoopen", "-noverify", "-mountpoint", mountPoint.path, dmg.path])
        guard status == 0 else { throw AppInstallError.mountFailed(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    public func detach(_ mountPoint: URL) throws {
        var (status, text) = try Self.run(["detach", mountPoint.path])
        if status != 0 { (status, text) = try Self.run(["detach", "-force", mountPoint.path]) }
        guard status == 0 else { throw AppInstallError.mountFailed("detach: \(text)") }
    }
}

public struct SecurityBundleInspector: BundleInspecting {
    public init() {}

    public func info(of app: URL) -> BundleInfo {
        // Read from disk each time: `Bundle(url:)` caches by path and would report a replaced bundle's old Info.plist.
        let plist = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        return BundleInfo(bundleId: plist?["CFBundleIdentifier"] as? String,
                          version: AppVersion.installedString(plist: plist))
    }

    public func verifySignature(of app: URL, teamID: String?) throws {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else {
            throw AppInstallError.signatureInvalid("cannot read the code signature")
        }
        var requirement: SecRequirement?
        if let teamID {
            let text = "anchor apple generic and certificate leaf[subject.OU] = \"\(teamID)\""
            guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess else {
                throw AppInstallError.signatureInvalid("bad team requirement")
            }
        }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        var error: Unmanaged<CFError>?
        let status = SecStaticCodeCheckValidityWithErrors(code, flags, requirement, &error)
        guard status == errSecSuccess else {
            let text = error.map { CFErrorCopyDescription($0.takeRetainedValue()) as String } ?? "OSStatus \(status)"
            throw AppInstallError.signatureInvalid(text)
        }
    }
}

/// Resumable download over URLSession: appends to `part`, asks for `Range: bytes=<size>-`.
public struct URLSessionDMGDownloader: DMGDownloading {
    public init() {}

    public func download(_ url: URL, to part: URL, expectedSize: Int64, progress: @Sendable (Int64, Int64) -> Void) async throws {
        let fm = FileManager.default
        var have = ((try? fm.attributesOfItem(atPath: part.path))?[.size] as? NSNumber)?.int64Value ?? 0
        if have > expectedSize { try? fm.removeItem(at: part); have = 0 }
        if have == expectedSize { progress(have, expectedSize); return }
        var req = URLRequest(url: url)
        req.setValue("QuantumPortal", forHTTPHeaderField: "User-Agent")
        if have > 0 { req.setValue("bytes=\(have)-", forHTTPHeaderField: "Range") }
        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        switch http.statusCode {
        case 206 where have > 0: break
        case 200: have = 0   // the server ignored the range: start over
        default: throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }
        if have == 0 || !fm.fileExists(atPath: part.path) { fm.createFile(atPath: part.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: part)
        defer { try? handle.close() }
        if have == 0 { try handle.truncate(atOffset: 0) }
        try handle.seekToEnd()
        var done = have
        var buffer = Data()
        buffer.reserveCapacity(1 << 18)
        progress(done, expectedSize)
        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= 1 << 18 {
                try handle.write(contentsOf: buffer); done += Int64(buffer.count); buffer.removeAll(keepingCapacity: true)
                progress(done, expectedSize)
                try Task.checkCancellation()
            }
        }
        if !buffer.isEmpty { try handle.write(contentsOf: buffer); done += Int64(buffer.count) }
        progress(done, expectedSize)
    }
}
