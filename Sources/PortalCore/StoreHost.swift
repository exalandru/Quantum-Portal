import Foundation
import QuantumStore

/// What the store summary card shows.
public struct StoreSummary: Sendable, Hashable {
    public var root: URL
    public var usedBytes: Int64
    public var freeBytes: Int64?
    public var volumeName: String?
    public var installedModels: Int
}

/// Opens the shared model store at `QP_STORE_ROOT` or the dev root (plan D6). Never the App Group.
public final class StoreHost: Sendable {
    public static let defaultRoot = URL(fileURLWithPath: "$QUANTUM_DEV_DATA/QuantumStore", isDirectory: true)

    public let root: URL
    public let store: ModelStore

    public static func resolveRoot(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let path = environment["QP_STORE_ROOT"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return defaultRoot
    }

    public init(root: URL = StoreHost.resolveRoot()) {
        self.root = root
        self.store = ModelStore(layout: StoreLayout(root: root))
    }

    /// Creates the store when absent.
    public func open() async throws { try await store.open() }

    public func cachedCatalogue() async throws -> Catalogue? {
        try await CatalogueClient().cached(store: store)
    }

    public func refreshCatalogue(transport: any BlobTransport = URLSessionTransport()) async throws -> Catalogue {
        try await CatalogueClient().refresh(store: store, transport: transport)
    }

    public func installs() async throws -> Installs { try await store.installs() }

    /// Real numbers: bytes of the blob files on disk, free space and name of the volume.
    public func summary(installs: Installs) -> StoreSummary {
        let layout = store.layout
        var used: Int64 = 0
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        if let e = FileManager.default.enumerator(at: layout.blobsDir, includingPropertiesForKeys: keys) {
            for case let url as URL in e {
                let v = try? url.resourceValues(forKeys: Set(keys))
                if v?.isRegularFile == true { used += Int64(v?.fileSize ?? 0) }
            }
        }
        let values = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeNameKey])
        return StoreSummary(root: root, usedBytes: used, freeBytes: values?.volumeAvailableCapacityForImportantUsage,
                            volumeName: values?.volumeName, installedModels: installs.installed.count)
    }
}
