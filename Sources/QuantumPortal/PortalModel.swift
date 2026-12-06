import AppKit
import Observation
import PortalCore
import QuantumStore

enum PortalSection: Hashable { case apps, models, activity }

@MainActor
@Observable
final class PortalModel {
    var section: PortalSection = .apps
    var selectedAppId: String?
    private(set) var rows: [AppRow] = []
    private(set) var summary: StoreSummary?
    private(set) var offline = false
    private(set) var refreshing = false
    private(set) var lastChecked: Date?
    private(set) var loadError: String?
    private(set) var installedURLs: [String: URL] = [:]   // by appId
    let machine = MachineInfo.summary()
    let storeRoot: URL

    @ObservationIgnored private let host: StoreHost
    @ObservationIgnored private let locator: any AppLocator = WorkspaceAppLocator()
    @ObservationIgnored private var apps: AppsCatalogue?
    @ObservationIgnored private var catalogue: Catalogue?
    @ObservationIgnored private var installs = Installs(requirements: [], installed: [])
    @ObservationIgnored private var started = false

    init() {
        let h = StoreHost()
        host = h
        storeRoot = h.root
    }

    var selectedRow: AppRow? { rows.first { $0.id == selectedAppId } ?? rows.first }

    func start() async {
        guard !started else { return }
        started = true
        do { apps = try AppsCatalogue.bundled() } catch { loadError = "apps.json: \(error)" }
        do {
            try await host.open()
            catalogue = try await host.cachedCatalogue()
            installs = try await host.installs()
        } catch {
            loadError = "Store at \(storeRoot.path): \(error)"
        }
        rebuild()
        selectedAppId = rows.first?.id
        await refresh()
    }

    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            catalogue = try await host.refreshCatalogue()
            offline = false
            lastChecked = Date()
        } catch {
            offline = true   // keep the cached catalogue
        }
        if let latest = try? await host.installs() { installs = latest }
        rebuild()
    }

    private func rebuild() {
        guard let apps else { rows = []; return }
        var versions: [String: String?] = [:]
        var urls: [String: URL] = [:]
        for app in apps.apps {
            if let found = locator.locate(bundleId: app.bundleId) {
                versions[app.bundleId] = .some(found.version)
                urls[app.appId] = found.url
            }
        }
        installedURLs = urls
        rows = Library.rows(apps: apps, catalogue: catalogue, installs: installs, installedVersions: versions)
        summary = host.summary(installs: installs)
    }

    func open(_ row: AppRow) {
        guard let url = installedURLs[row.id] else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}
