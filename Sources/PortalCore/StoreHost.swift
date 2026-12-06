import Foundation
import QuantumStore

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
}
