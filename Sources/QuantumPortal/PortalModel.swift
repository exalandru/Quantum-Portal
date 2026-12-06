import AppKit
import Observation
import PortalCore
import QuantumStore
import QuantumUI

enum PortalSection: Hashable { case apps, models, activity }

struct RemoveRequest: Identifiable {
    var id: String { plan.modelId }
    var plan: RemovalPlan
    var displayName: String
    var iconAppId: String?
}

struct Notice: Identifiable {
    enum Style { case info, warn, down }
    let id = UUID()
    var style: Style
    var text: String
}

@MainActor
@Observable
final class PortalModel {
    var section: PortalSection = .apps
    var selectedAppId: String?
    var modelFilter: ModelFilter = .all
    var removeRequest: RemoveRequest?
    var licenseInfo: LicenseSheetContent?
    var notice: Notice?
    private(set) var rows: [AppRow] = []
    private(set) var breakdown = StorageBreakdown()
    private(set) var volume = VolumeInfo(name: nil, freeBytes: nil)
    private(set) var storeAvailable = false
    private(set) var offline = false
    private(set) var refreshing = false
    private(set) var lastChecked: Date?
    private(set) var loadError: String?
    private(set) var installedURLs: [String: URL] = [:]   // by appId
    private(set) var installs = Installs(requirements: [], installed: [])
    private(set) var installedBlobs: [InstalledBlobs] = []
    private(set) var catalogue: Catalogue?
    private(set) var apps: AppsCatalogue?
    let machine = MachineInfo.summary()
    let storeRoot: URL
    let ops: OperationCenter

    @ObservationIgnored private let host: StoreHost
    @ObservationIgnored private let locator: any AppLocator = WorkspaceAppLocator()
    @ObservationIgnored private var started = false

    init() {
        let h = StoreHost()
        host = h
        storeRoot = h.root
        ops = OperationCenter(store: h.store)
        ops.onFinished = { [weak self] in await self?.reload() }
    }

    var selectedRow: AppRow? { rows.first { $0.id == selectedAppId } ?? rows.first }

    func entry(_ modelId: String) -> CatalogueEntry? { catalogue?.models.first { $0.modelId == modelId } }

    var cards: [ModelCard] {
        guard let apps else { return [] }
        return ModelsLibrary.cards(catalogue: catalogue, apps: apps, installs: installs, installed: installedBlobs,
                                   installedAppIds: Set(installedURLs.keys), filter: modelFilter)
    }

    /// Cards for counting (ignores the filter).
    var allCards: [ModelCard] {
        guard let apps else { return [] }
        return ModelsLibrary.cards(catalogue: catalogue, apps: apps, installs: installs, installed: installedBlobs,
                                   installedAppIds: Set(installedURLs.keys))
    }

    func start() async {
        guard !started else { return }
        started = true
        do { apps = try AppsCatalogue.bundled() } catch { loadError = "apps.json: \(error)" }
        do {
            try await host.open()
            catalogue = try await host.cachedCatalogue()
            storeAvailable = true
        } catch {
            loadError = "Store at \(storeRoot.path): \(error)"
        }
        await reload()
        selectedAppId = rows.first?.id
        #if DEBUG
        debugPreview()
        #endif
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
        await reload()
    }

    /// Re-reads installs.json and the installed manifests, then rebuilds every derived value.
    func reload() async {
        if let latest = try? await host.installs() { installs = latest }
        let layout = host.store.layout
        let current = installs
        installedBlobs = await Task.detached { InstalledBlobs.load(layout: layout, installs: current) }.value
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
        breakdown = StorageMath.breakdown(installed: installedBlobs, apps: apps)
        volume = VolumeInfo.read(at: host.store.layout.blobRoot)
    }

    func open(_ row: AppRow) {
        guard let url = installedURLs[row.id] else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Model operations

    /// Get from an app's detail: the requirement is added for that app only (decision D-b).
    func get(_ model: ModelRow, variant: Variant, for app: AppEntry) {
        guard let entry = entry(model.modelId) else { return }
        let minRelease = app.requirements.first { $0.modelId == model.modelId }?.minRelease ?? 1
        ops.submit(entry: entry, variant: variant, kind: .get, holders: [AppHolder(app: app.bundleId, minRelease: minRelease)])
    }

    /// Get from the Models view: every app that lists the model gets the requirement (decision D-b).
    func get(_ card: ModelCard, variant: Variant) {
        guard let apps else { return }
        let holders = ModelOperations.holders(modelId: card.modelId, apps: apps,
                                              fallbackApp: Bundle.main.bundleIdentifier ?? "com.exalandru.portal")
        ops.submit(entry: card.entry, variant: variant, kind: .get, holders: holders)
    }

    func switchVariant(modelId: String, from: Variant, to: Variant) {
        guard let entry = entry(modelId), from != to else { return }
        ops.submit(entry: entry, variant: to, kind: .change(from: from), holders: [])
    }

    func requestRemove(modelId: String) {
        guard let apps, !ops.isBusy(modelId),
              let plan = RemovalPlan.make(modelId: modelId, installs: installs, installed: installedBlobs, apps: apps)
        else { return }
        let name = entry(modelId)?.displayName ?? modelId
        let icon = apps.apps.first { a in a.requirements.contains { $0.modelId == modelId } }?.appId
        removeRequest = RemoveRequest(plan: plan, displayName: name, iconAppId: icon)
    }

    func confirmRemove() {
        guard let req = removeRequest else { return }
        removeRequest = nil
        Task {
            do {
                let o = try await ModelOperations.remove(store: host.store, plan: req.plan)
                await reload()
                let freed = Library.formatBytes(o.gc.removedBlobBytes)
                if o.heldBy.isEmpty {
                    notice = Notice(style: .info, text: "Removed \(req.displayName) · freed \(freed)")
                } else {
                    notice = Notice(style: .warn, text: "Removed \(req.displayName) · freed \(freed). In use by \(o.heldBy.joined(separator: ", ")) — the rest is freed when it quits.")
                }
            } catch {
                await reload()
                notice = Notice(style: .down, text: "Could not remove \(req.displayName): \(OperationCenter.message(error))")
            }
        }
    }

    #if DEBUG
    /// Debug builds only: `QP_DEBUG_LICENSE=published|converted` shows the license sheet without a real click-through
    /// model (no catalogue model is click-through today). Never compiled into `make app`.
    private func debugPreview() {
        guard let mode = ProcessInfo.processInfo.environment["QP_DEBUG_LICENSE"], let entry = catalogue?.models.first else { return }
        var c = LicenseSheetContent(entry: entry, variant: .q6)
        c.reviewOnly = false
        c.converted = mode == "converted"
        c.title = c.converted ? "Convert MiniMax H3-Image on this Mac" : "Get Qwen-Image 2.1"
        c.licenseName = c.converted ? "MiniMax Community License" : "Qwen Research License"
        c.label = c.converted ? "Not licensed in the EU, the UK, South Korea or the USA" : "Research and evaluation only"
        c.restrictions = c.converted
            ? ["MiniMax grants this license only outside those territories. Only accept if you are located in, and use the model from, a licensed territory."]
            : ["This model may not be used for commercial work. Images made with it are labelled \"Qwen-Image 2.1 \u{00B7} research\"."]
        c.checkboxText = c.converted
            ? "I have read the MiniMax Community License and confirm I am located in, and will use the model from, a licensed territory."
            : "I have read the Qwen Research License and will use this model for research or evaluation only."
        c.acceptTitle = c.converted ? "Accept & Convert" : "Accept & Download"
        licenseInfo = c
    }
    #endif

    /// appId whose icon represents the model in sheets: the first app that lists it.
    func iconApp(for modelId: String) -> String? {
        apps?.apps.first { a in a.requirements.contains { $0.modelId == modelId } }?.appId
    }

    func appName(_ appId: String) -> String { apps?.apps.first { $0.appId == appId }?.displayName ?? appId }

    func showLicense(_ card: ModelCard) {
        licenseInfo = LicenseSheetContent(entry: card.entry, variant: card.installedVariant ?? card.variants.first?.variant ?? .q8)
    }
}
