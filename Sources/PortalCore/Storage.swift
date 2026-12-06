import Foundation
import QuantumStore

/// Identifies one installable unit: a variant of a model.
public struct ModelKey: Sendable, Hashable {
    public var modelId: String
    public var variant: Variant
    public init(modelId: String, variant: Variant) { self.modelId = modelId; self.variant = variant }
}

/// The distinct blobs (digest → bytes) an installed manifest references.
public struct InstalledBlobs: Sendable, Hashable {
    public var modelId: String
    public var variant: Variant
    public var release: Int
    public var blobs: [String: Int64]

    public init(modelId: String, variant: Variant, release: Int, blobs: [String: Int64]) {
        self.modelId = modelId; self.variant = variant; self.release = release; self.blobs = blobs
    }

    public init(manifest m: ModelManifest) {
        var blobs: [String: Int64] = [:]
        for c in m.components.values { for f in c.files { blobs[f.sha256] = f.bytes } }
        for f in m.files.values { blobs[f.sha256] = f.bytes }
        self.init(modelId: m.modelId, variant: m.variant, release: m.release, blobs: blobs)
    }

    public var key: ModelKey { ModelKey(modelId: modelId, variant: variant) }
    public var bytes: Int64 { blobs.values.reduce(0, +) }

    /// Reads the manifest of every installed model from the store. Unreadable manifests are skipped.
    public static func load(layout: StoreLayout, installs: Installs) -> [InstalledBlobs] {
        installs.installed.compactMap { e in
            let url = layout.manifestURL(modelId: e.modelId, variant: e.variant, release: e.release)
            guard let data = try? Data(contentsOf: url), let m = try? ModelManifest.decode(from: data) else { return nil }
            return InstalledBlobs(manifest: m)
        }
    }
}

public struct AppShare: Sendable, Hashable {
    public var appId: String
    public var name: String
    public var bytes: Int64
    public init(appId: String, name: String, bytes: Int64) { self.appId = appId; self.name = name; self.bytes = bytes }
}

/// Numbers of the storage card (decision D-h).
public struct StorageBreakdown: Sendable, Hashable {
    /// Distinct blob bytes of every installed manifest.
    public var totalBytes: Int64 = 0
    /// Bytes of the models only one app lists, per app, in apps.json order (apps with 0 omitted).
    public var perApp: [AppShare] = []
    /// Bytes of the models two or more apps list.
    public var sharedBytes: Int64 = 0
    /// Bytes of installed models no app lists.
    public var unassignedBytes: Int64 = 0
    /// Σ over shared models of (apps listing it − 1) × size.
    public var savedBytes: Int64 = 0
    /// Distinct blob bytes per installed model (all its installed variants).
    public var modelBytes: [String: Int64] = [:]
    public var installedModelCount = 0
    public init() {}
}

public enum StorageMath {
    /// Bytes deleted by removing `keys`: blobs of the removed variants that no remaining variant references.
    public static func bytesFreed(removing keys: Set<ModelKey>, installed: [InstalledBlobs]) -> Int64 {
        var kept = Set<String>()
        for m in installed where !keys.contains(m.key) { kept.formUnion(m.blobs.keys) }
        var freed: [String: Int64] = [:]
        for m in installed where keys.contains(m.key) {
            for (digest, bytes) in m.blobs where !kept.contains(digest) { freed[digest] = bytes }
        }
        return freed.values.reduce(0, +)
    }

    public static func breakdown(installed: [InstalledBlobs], apps: AppsCatalogue) -> StorageBreakdown {
        var out = StorageBreakdown()
        var all: [String: Int64] = [:]
        var perModel: [String: [String: Int64]] = [:]
        for m in installed {
            all.merge(m.blobs) { a, _ in a }
            perModel[m.modelId, default: [:]].merge(m.blobs) { a, _ in a }
        }
        out.totalBytes = all.values.reduce(0, +)
        out.installedModelCount = perModel.count
        var perApp: [String: Int64] = [:]
        for (modelId, blobs) in perModel {
            let size = blobs.values.reduce(0, +)
            out.modelBytes[modelId] = size
            let listing = apps.apps.filter { app in app.requirements.contains { $0.modelId == modelId } }
            switch listing.count {
            case 0: out.unassignedBytes += size
            case 1: perApp[listing[0].appId, default: 0] += size
            default:
                out.sharedBytes += size
                out.savedBytes += Int64(listing.count - 1) * size
            }
        }
        out.perApp = apps.apps.compactMap { app in
            guard let b = perApp[app.appId], b > 0 else { return nil }
            return AppShare(appId: app.appId, name: app.displayName, bytes: b)
        }
        return out
    }
}

/// Name and free space of the volume holding the blobs.
public struct VolumeInfo: Sendable, Hashable {
    public var name: String?
    public var freeBytes: Int64?
    public init(name: String?, freeBytes: Int64?) { self.name = name; self.freeBytes = freeBytes }

    public static func read(at url: URL) -> VolumeInfo {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeNameKey])
        return VolumeInfo(name: values?.volumeName, freeBytes: values?.volumeAvailableCapacityForImportantUsage)
    }
}
