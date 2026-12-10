import Foundation
import QuantumStore

/// Opens the shared model store at the root `StoreLocation.resolve()` names (`QP_STORE_ROOT`, else the
/// per-user location). Never the App Group.
public final class StoreHost: Sendable {
    public let root: URL
    public let store: ModelStore

    /// The root a process started with `environment` uses. `home` is injectable so tests never read the real Library.
    public static func resolveRoot(environment: [String: String] = ProcessInfo.processInfo.environment,
                                   home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        StoreLocation.resolve(environment: environment, home: home)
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
