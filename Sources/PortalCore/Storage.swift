import Foundation
import QuantumStore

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

extension StorageMath {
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
