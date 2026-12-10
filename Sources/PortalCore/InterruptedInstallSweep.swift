import Darwin
import Foundation

/// Repairs what a crashed or force-quit app install left behind. Runs once at launch, before any install can
/// start. Touches only names the installer creates: `.QuantumPortal-*` in an applications directory and
/// `mnt-*` under the Portal's staging root.
public enum InterruptedInstallSweep {
    public static let stagingPrefix = ".QuantumPortal-"
    public static let mountPrefix = "mnt-"

    public struct Report: Sendable, Equatable {
        public var restored: [URL] = []
        public var removedStaging: [URL] = []
        public var detachedMounts: [URL] = []
        public var removedMountDirectories: [URL] = []
        public var failures: [String] = []
    }

    /// True when `url` is the root of a mounted file system (its device differs from its parent's).
    public static let isMountPoint: @Sendable (URL) -> Bool = { url in
        var a = stat(), b = stat()
        guard lstat(url.path, &a) == 0, lstat(url.deletingLastPathComponent().path, &b) == 0 else { return false }
        return a.st_dev != b.st_dev
    }

    @discardableResult
    public static func run(applicationDirectories: [URL], stagingRoot: URL,
                           files: any FileOperating = SystemFiles(), mounter: any ImageMounting = HdiutilMounter(),
                           isMountPoint: @Sendable (URL) -> Bool = InterruptedInstallSweep.isMountPoint) -> Report {
        var report = Report()
        var seen = Set<String>()
        for dir in applicationDirectories where seen.insert(dir.standardizedFileURL.path).inserted {
            sweepApplications(dir, files: files, report: &report)
        }
        sweepMounts(stagingRoot, files: files, mounter: mounter, isMountPoint: isMountPoint, report: &report)
        return report
    }

    private static func children(_ dir: URL, prefix: String, files: any FileOperating) -> [URL] {
        // `list` skips hidden files, so this reads the directory directly: the staging names start with a dot.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) }.sorted().map { dir.appendingPathComponent($0, isDirectory: true) }
    }

    private static func sweepApplications(_ dir: URL, files: any FileOperating, report: inout Report) {
        for staging in children(dir, prefix: stagingPrefix, files: files) {
            let old = staging.appendingPathComponent("old", isDirectory: true)
            let bundles = ((try? FileManager.default.contentsOfDirectory(atPath: old.path)) ?? []).filter { $0.hasSuffix(".app") }
            var restoredAll = true
            for name in bundles {
                let destination = dir.appendingPathComponent(name)
                guard !files.exists(destination) else { continue }
                do {
                    try files.move(old.appendingPathComponent(name), to: destination)
                    report.restored.append(destination)
                } catch {
                    restoredAll = false
                    report.failures.append("restore \(name): \(error)")
                }
            }
            // Never delete a staging directory that may still hold the only copy of an app.
            guard restoredAll else { continue }
            do { try files.remove(staging); report.removedStaging.append(staging) }
            catch { report.failures.append("remove \(staging.lastPathComponent): \(error)") }
        }
    }

    private static func sweepMounts(_ root: URL, files: any FileOperating, mounter: any ImageMounting,
                                    isMountPoint: @Sendable (URL) -> Bool, report: inout Report) {
        for mount in children(root, prefix: mountPrefix, files: files) {
            if isMountPoint(mount) {
                do { try mounter.detach(mount); report.detachedMounts.append(mount) }
                catch {
                    // Removing a directory that is still a mount point would delete the image's files.
                    report.failures.append("detach \(mount.lastPathComponent): \(error)")
                    continue
                }
            }
            do { try files.remove(mount); report.removedMountDirectories.append(mount) }
            catch { report.failures.append("remove \(mount.lastPathComponent): \(error)") }
        }
    }
}
