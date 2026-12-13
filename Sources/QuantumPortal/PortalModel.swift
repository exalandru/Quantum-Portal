import AppKit
import Observation
import PortalCore
import QuantumUpdates
import QuantumStore
import QuantumUI

enum PortalSection: Hashable { case apps, models, activity }

struct RemoveRequest: Identifiable {
    var id: String { plan.modelId }
    var plan: RemovalPlan
    var displayName: String
    var iconAppId: String?
}

/// A chosen Move Store target waiting for the user's confirmation.
struct MoveRequest: Identifiable {
    let id = UUID()
    var target: URL
    var bytes: Int64
    var volume: VolumeInfo
    var check: MoveStoreCheck
}

/// The relocation that is running (shown in Activity with an indeterminate spinner).
struct MoveRun: Equatable {
    var target: URL
    var bytes: Int64
    var began: Date
}

struct Notice: Identifiable {
    enum Style { case info, warn, down }
    let id = UUID()
    var style: Style
    var text: String
    /// An app that can be opened from the notice ("Open <name>", decision D-d).
    var openAppId: String?
}

/// An install or update waiting for the user to quit the running app (decision D-d).
struct QuitRequest: Identifiable {
    var id: String { job.app.appId }
    var job: AppInstallCenter.Job
}

enum ChangelogState {
    case loading
    case loaded([ChangelogRelease])
    case failed(String)
}

@MainActor
@Observable
final class PortalModel {
    var section: PortalSection = .apps
    var selectedAppId: String?
    var modelFilter: ModelFilter = .all
    /// The chosen section chip (click again = all); `nil` = every section.
    var selectedSection: ModelSection?
    /// Sections the user folded by clicking their title.
    var foldedSections: Set<ModelSection> = []
    var changelogAppId: String?
    private(set) var changelogState: ChangelogState = .loading
    var removeRequest: RemoveRequest?
    var licenseInfo: LicenseSheetContent?
    var notice: Notice?
    var showSettings = false
    var moveRequest: MoveRequest?
    private(set) var moving: MoveRun?
    private(set) var activity: ActivityLog
    private(set) var hasToken = false
    var tokenError: String?
    private(set) var rows: [AppRow] = []
    private(set) var breakdown = StorageBreakdown()
    private(set) var volume = VolumeInfo(name: nil, freeBytes: nil)
    private(set) var storeAvailable = false
    private(set) var catalogueFailure: CatalogueFailure?   // nil: the last refresh succeeded
    private(set) var refreshing = false
    private(set) var lastChecked: Date?
    private(set) var loadError: String?
    private(set) var installedURLs: [String: URL] = [:]   // by appId
    /// Bundle ids of the apps found on this Mac that apps.json lists or that hold a requirement record in the store.
    private(set) var installedBundleIds: Set<String> = []
    /// Which installed app cannot work without which model: each installed bundle's own requirements file, else apps.json.
    private(set) var requirementRules = RequirementRules(apps: nil)
    private(set) var installs = Installs(requirements: [], installed: [])
    private(set) var installedBlobs: [InstalledBlobs] = []
    /// Downloads other apps are running (store `downloads/` records), shown as "Downloading in <App>…".
    private(set) var downloads: [DownloadRecord] = []
    private(set) var catalogue: Catalogue?
    private(set) var apps: AppsCatalogue?
    let machine = MachineInfo.summary()
    let storeRoot: URL
    let ops: OperationCenter
    let appOps: AppInstallCenter
    var quitRequest: QuitRequest?
    private(set) var releases: [String: ReleaseLookup] = [:]   // by appId

    @ObservationIgnored private let host: StoreHost
    @ObservationIgnored private let activityURL: URL
    @ObservationIgnored private let tokenStore = HFTokenStore()
    @ObservationIgnored private let tokenCache = HFTokenCache()
    @ObservationIgnored private let locator: any AppLocator
    @ObservationIgnored private var started = false
    @ObservationIgnored private var storeObserver: StoreChangeObserver?
    @ObservationIgnored private var reloading = false
    @ObservationIgnored private var reloadAgain = false
    @ObservationIgnored private var installSweepDone = false   // installs start only after the launch sweep
    @ObservationIgnored private let releaseClient: ReleaseClient
    @ObservationIgnored private let preferences: PortalPreferences
    /// Portal's own release check (QuantumUpdates, repository Quantum-Portal). A notice only: Portal does not install itself.
    let selfUpdate: UpdateNotifier
    /// Settings → "Test versions": offer `-rc.N` pre-releases next to finals. OFF by default (owner decision).
    var testVersions: Bool {
        didSet {
            guard testVersions != oldValue else { return }
            preferences.testVersions = testVersions
            selfUpdate.testVersions = testVersions
            Task { await refreshReleases(force: true) }
        }
    }
    @ObservationIgnored private var justInstalled: [String: InstalledApp] = [:]   // by bundle id, until Launch Services catches up
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev" }

    init() {
        let seam = TestSeam(arguments: ProcessInfo.processInfo.arguments)
        let prefs = PortalPreferences(defaults: seam.userDefaults)
        preferences = prefs
        testVersions = prefs.testVersions
        selfUpdate = PortalSelfUpdate.notifier(
            running: PortalSelfUpdate.runningVersion(), state: DefaultsUpdateState(defaults: seam.userDefaults),
            http: seam.releaseFeed == nil ? URLSessionUpdateHTTP() : PortalSelfUpdate.OfflineHTTP(), testVersions: prefs.testVersions)
        if let feed = seam.releaseFeed {
            releaseClient = ReleaseClient(fetcher: FileFeedFetcher(directory: feed), cacheDir: feed.appendingPathComponent("cache"),
                                          userAgent: PortalModel.version)
        } else {
            releaseClient = ReleaseClient(userAgent: PortalModel.version)
        }
        locator = seam.installedVersions.flatMap { FixtureAppLocator(file: $0) } ?? WorkspaceAppLocator()
        let h = StoreHost()
        host = h
        storeRoot = h.root
        let cache = tokenCache
        ops = OperationCenter(store: h.store, transport: URLSessionTransport(bearerToken: { cache.token }))
        let url = ProcessInfo.processInfo.environment["QP_ACTIVITY_FILE"].map { URL(fileURLWithPath: $0) } ?? ActivityStore.defaultURL()
        activityURL = url
        activity = ActivityStore.load(from: url)
        var downloader: any DMGDownloading = URLSessionDMGDownloader()
        #if DEBUG
        if let ms = ProcessInfo.processInfo.environment["QP_DEBUG_DOWNLOAD_DELAY"].flatMap(UInt64.init) {
            downloader = SlowDMGDownloader(inner: downloader, millisecondsPerChunk: ms)
        }
        #endif
        appOps = AppInstallCenter(installer: AppInstaller(downloader: downloader))
        appOps.onOutcome = { [weak self] outcome in self?.finish(outcome) }
        ops.onFinished = { [weak self] in await self?.reload() }
        ops.onOutcome = { [weak self] outcome in self?.record(outcome) }
    }

    // MARK: Activity

    func record(_ entry: ActivityEntry) {
        activity.record(entry)
        try? ActivityStore.save(activity, to: activityURL)
    }

    func clearActivity(_ id: UUID) {
        activity.remove(id)
        try? ActivityStore.save(activity, to: activityURL)
    }

    private func record(_ o: OperationCenter.Outcome) {
        let name = o.job.entry.displayName
        let variant = o.job.key.variant.rawValue
        let appNames = o.job.holders.compactMap { h in apps?.apps.first { $0.bundleId == h.app }?.displayName }
        let kind: ActivityEntry.Kind
        var from: String?
        var title: String
        switch o.job.kind {
        case .get:
            kind = .get; title = ActivityText.got(model: name, variant: variant, apps: appNames)
        case .change(let f):
            kind = .change; from = f.rawValue; title = ActivityText.switched(model: name, from: f.rawValue, to: variant)
        }
        var error: String?
        let result: ActivityEntry.Result
        switch o.result {
        case .ok: result = .ok
        case .cancelled: result = .cancelled; title = "\(name)\(ActivityText.variantLabel(variant)) cancelled"
        case .failed(let m):
            result = .failed; error = m
            title = kind == .get ? "\(name)\(ActivityText.variantLabel(variant)) could not be installed"
                                 : "\(name) could not be switched from \(from ?? "?") to \(variant)"
        }
        record(ActivityEntry(kind: kind, result: result, title: title, error: error, bytes: o.bytes > 0 ? o.bytes : nil,
                             duration: o.duration, modelId: o.job.entry.modelId, variant: variant, fromVariant: from))
    }

    /// Retry of a failed history row: submits the same operation again.
    func retry(_ e: ActivityEntry) {
        guard e.canRetry, let modelId = e.modelId, let raw = e.variant, let variant = Variant(rawValue: raw),
              let entry = entry(modelId), let apps else { return }
        switch e.kind {
        case .get:
            let holders = ModelOperations.holders(modelId: modelId, apps: apps, fallbackApp: Bundle.main.bundleIdentifier ?? "com.exalandru.portal")
            ops.submit(entry: entry, variant: variant, kind: .get, holders: holders)
        case .change:
            guard let f = e.fromVariant.flatMap(Variant.init(rawValue:)) else { return }
            ops.submit(entry: entry, variant: variant, kind: .change(from: f), holders: [])
        default: return
        }
    }

    // MARK: Hugging Face token

    func loadToken() {
        hasToken = tokenStore.exists()
        if hasToken { tokenCache.token = tokenStore.read() }
    }

    func saveToken(_ value: String) {
        tokenError = nil
        do {
            try tokenStore.save(value)
            tokenCache.token = tokenStore.read()
            hasToken = tokenStore.exists()
        } catch { tokenError = UserMessage.text(error) }
    }

    func removeToken() {
        tokenError = nil
        do {
            try tokenStore.remove()
            tokenCache.token = nil
            hasToken = false
        } catch { tokenError = UserMessage.text(error) }
    }

    // MARK: Move Store

    var blobRoot: URL { host.store.layout.blobRoot }
    var metadataRoot: URL { storeRoot }

    /// Choose a folder, then show the confirmation sheet.
    func requestMoveStore() {
        guard moving == nil else { return }
        if !ops.running.isEmpty {
            notice = Notice(style: .warn, text: "Wait for the running downloads to finish before moving the store.")
            return
        }
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["QP_DEBUG_MOVE_TARGET"], !path.isEmpty {
            prepareMove(to: URL(fileURLWithPath: path, isDirectory: true)); return
        }
        #endif
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose where the model files (blobs) are stored. Metadata stays in \(storeRoot.path)."
        panel.directoryURL = blobRoot.deletingLastPathComponent()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        prepareMove(to: url)
    }

    func prepareMove(to target: URL) {
        let layout = host.store.layout
        Task {
            let bytes = await Task.detached { Self.diskBytes([layout.blobsDir, layout.tmpDir]) }.value
            let volume = VolumeInfo.read(at: target)
            let same = target.resolvingSymlinksInPath().standardizedFileURL.path
                == layout.blobRoot.resolvingSymlinksInPath().standardizedFileURL.path
            let check = MoveStoreCheck.assess(bytesToCopy: bytes, targetFree: volume.freeBytes, sameLocation: same)
            moveRequest = MoveRequest(target: target, bytes: bytes, volume: volume, check: check)
        }
    }

    nonisolated static func diskBytes(_ dirs: [URL]) -> Int64 {
        var n: Int64 = 0
        for dir in dirs {
            guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { continue }
            for case let u as URL in e {
                let v = try? u.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                if v?.isRegularFile == true { n += Int64(v?.fileSize ?? 0) }
            }
        }
        return n
    }

    func confirmMove() {
        guard let req = moveRequest, req.check.allowed, moving == nil else { return }
        moveRequest = nil
        showSettings = false
        let run = MoveRun(target: req.target, bytes: req.bytes, began: Date())
        moving = run
        Task {
            do {
                try await host.store.relocateBlobs(to: req.target)
                notice = Notice(style: .info, text: "Model files moved to \(req.target.path)")
                finishMove(run, result: .ok, error: nil)
            } catch let e as StoreError where e == .busy {
                let text = MoveStoreCheck.quitMessage(bundleIds: LeaseScan.foreignHolders(layout: host.store.layout))
                notice = Notice(style: .warn, text: "Could not move the model files. \(text)")
                finishMove(run, result: .failed, error: text)
            } catch {
                let text = OperationCenter.message(error)
                notice = Notice(style: .down, text: "Could not move the model files: \(text)")
                finishMove(run, result: .failed, error: text)
            }
        }
    }

    private func finishMove(_ run: MoveRun, result: ActivityEntry.Result, error: String?) {
        moving = nil
        record(ActivityEntry(kind: .moveStore, result: result,
                             title: result == .ok ? ActivityText.moved(to: run.target.path) : "Moving the model files to \(run.target.path) failed",
                             error: error, bytes: run.bytes, duration: Date().timeIntervalSince(run.began)))
        Task { await reload() }
    }

    /// Operations running or queued (Activity segment count).
    var runningCount: Int { ops.running.count + appOps.running.count + (moving == nil ? 0 : 1) }

    var selectedRow: AppRow? { rows.first { $0.id == selectedAppId } ?? rows.first }

    func entry(_ modelId: String) -> CatalogueEntry? { catalogue?.models.first { $0.modelId == modelId } }

    /// Cards after the origin filter (Installed / Available / ...); the section chips count these.
    var originCards: [ModelCard] {
        guard let apps else { return [] }
        return ModelsLibrary.cards(catalogue: catalogue, apps: apps, installs: installs, installed: installedBlobs,
                                   installedBundleIds: installedBundleIds, rules: requirementRules, downloads: downloads, filter: modelFilter)
    }

    /// The sections of the Models view, in the mockup's order; every section when no chip is chosen, else that one.
    var modelGroups: [ModelsLibrary.Group] {
        let all = ModelsLibrary.groups(visible: originCards, all: allCards)
        guard let only = selectedSection else { return all }
        return all.filter { $0.section == only }
    }

    /// The chip row: every section with the number of cards that pass the filter.
    var sectionChips: [(section: ModelSection, count: Int)] {
        ModelsLibrary.groups(visible: originCards, all: allCards).map { ($0.section, $0.cards.count) }
    }

    func toggleSection(chip: ModelSection) { selectedSection = selectedSection == chip ? nil : chip }
    func toggleFold(_ s: ModelSection) { if !foldedSections.insert(s).inserted { foldedSections.remove(s) } }

    /// Cards for counting (ignores the filter).
    var allCards: [ModelCard] {
        guard let apps else { return [] }
        return ModelsLibrary.cards(catalogue: catalogue, apps: apps, installs: installs, installed: installedBlobs,
                                   installedBundleIds: installedBundleIds, rules: requirementRules, downloads: downloads)
    }

    func start() async {
        guard !started else { return }
        started = true
        selfUpdate.start()
        loadToken()
        do { apps = try AppsCatalogue.bundled() } catch { loadError = "The list of apps could not be read. Reinstall Quantum Portal." }
        sweepInterruptedInstalls()
        do {
            try await host.open()
            catalogue = try await host.cachedCatalogue()
            storeAvailable = true
        } catch {
            loadError = "Store at \(storeRoot.path): \(UserMessage.text(error))"
        }
        await reload()
        observeStore()
        reportPausedDownloads()
        selectedAppId = rows.first?.id
        #if DEBUG
        debugPreview()
        #endif
        await refresh(explicit: false)
    }

    /// `explicit`: the user pressed Check for Updates (releases are asked again at once, not once per 10 minutes).
    func refresh(explicit: Bool = true) async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        let releasesTask = Task { await refreshReleases(force: explicit) }
        do {
            catalogue = try await host.refreshCatalogue()
            catalogueFailure = nil
            lastChecked = Date()
        } catch {
            catalogueFailure = CatalogueFailure.classify(error)   // keep the cached catalogue
            record(ActivityEntry(kind: .catalogueRefresh, result: .failed, title: ActivityText.catalogueFailed,
                                 error: OperationCenter.message(error)))
        }
        await reload()
        await releasesTask.value
    }

    /// Asks GitHub for the latest release of every app (spec §3.4).
    func refreshReleases(force: Bool) async {
        guard let apps else { return }
        let client = releaseClient
        let channel = preferences.channel
        let found = await withTaskGroup(of: (String, ReleaseLookup).self) { group in
            for app in apps.apps { group.addTask { (app.appId, await client.latest(repo: app.githubRepo, force: force, channel: channel)) } }
            var out: [String: ReleaseLookup] = [:]
            for await (id, lookup) in group { out[id] = lookup }
            return out
        }
        releases = found
        rebuild()
    }

    /// Another process (a suite app) changed the store: reload, debounced, one reload at a time (`StoreChanges`, spec §4.4).
    private func observeStore() {
        guard storeObserver == nil, storeAvailable else { return }
        storeObserver = StoreChanges.observe(root: host.root) { [weak self] in self?.scheduleReload() }
    }

    func scheduleReload() {
        if reloading { reloadAgain = true; return }
        reloading = true
        Task { [weak self] in
            guard let self else { return }
            repeat {
                self.reloadAgain = false
                await self.reload()
            } while self.reloadAgain
            self.reloading = false
        }
    }

    /// Downloads this Portal paused at its last quit: said once; Get resumes where each stopped (the part files are kept).
    private func reportPausedDownloads() {
        let paused = host.store.takePausedDownloads()
        guard !paused.isEmpty else { return }
        let names = paused.map { p in entry(p.modelId)?.displayName ?? p.modelId }
        notice = Notice(style: .info, text: "Paused when you quit: \(names.joined(separator: ", ")). Get resumes where it stopped.")
    }

    /// Quit with downloads running: remembers them for the next launch. Called by the delegate once the user chose Quit.
    func recordPausedDownloads() {
        host.store.savePausedDownloads(ops.running.map { PausedDownload(rowId: nil, modelId: $0.key.modelId, variant: $0.key.variant) })
    }

    /// "Image Studio", "Upscaler" …: the app that owns a download record.
    func downloaderName(_ d: DownloadRecord) -> String {
        apps?.apps.first { $0.bundleId == d.bundleId }?.displayName ?? d.bundleId
    }

    /// True while another app downloads one of the model's variants.
    func isDownloadingElsewhere(_ modelId: String) -> Bool { downloads.contains { $0.modelId == modelId } }

    /// Re-reads installs.json and the installed manifests, then rebuilds every derived value.
    func reload() async {
        if let latest = try? await host.installs() { installs = latest }
        downloads = host.store.activeDownloads(excludingOwn: true)
        let layout = host.store.layout
        let current = installs
        installedBlobs = await Task.detached { InstalledBlobs.load(layout: layout, installs: current) }.value
        rebuild()
    }

    /// Once per launch, before `requestInstall` can start a job: puts back an app bundle a crashed install had set
    /// aside, removes its staging directory and detaches its stale mounts. Covers every directory an install can target.
    private func sweepInterruptedInstalls() {
        var directories = [URL(fileURLWithPath: "/Applications", isDirectory: true),
                           URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications", isDirectory: true)]
        for app in apps?.apps ?? [] {
            if let found = locator.locate(bundleId: app.bundleId) { directories.append(found.url.deletingLastPathComponent()) }
        }
        let installer = appOps.installer
        let report = InterruptedInstallSweep.run(applicationDirectories: directories, stagingRoot: installer.stagingRoot,
                                                 files: installer.files, mounter: installer.mounter)
        for failure in report.failures { NSLog("Quantum Portal: install sweep: %@", failure) }
        installSweepDone = true
    }

    private func rebuild() {
        guard let apps else { rows = []; return }
        var versions: [String: String?] = [:]
        var urls: [String: URL] = [:]
        for app in apps.apps {
            var located = locator.locate(bundleId: app.bundleId)
            if let j = justInstalled[app.bundleId] {
                let have = located?.version.flatMap(AppVersion.init), mine = j.version.flatMap(AppVersion.init)
                if located == nil || (have != nil && mine != nil && have! < mine!) { located = j }
            }
            if let found = located {
                versions[app.bundleId] = .some(found.version)
                urls[app.appId] = found.url
            }
        }
        installedURLs = urls
        installedBundleIds = ModelUsage.installedBundleIds(
            candidates: Array(Set(apps.apps.map(\.bundleId) + installs.requirements.map(\.app))),
            ownBundleId: Bundle.main.bundleIdentifier,
            isInstalled: { [locator, justInstalled] in locator.locate(bundleId: $0) != nil || justInstalled[$0] != nil })
        var own: [String: [String: Bool]] = [:]
        for id in installedBundleIds {
            let url = justInstalled[id]?.url ?? locator.locate(bundleId: id)?.url
            if let url, let mine = RequirementRules.read(appURL: url) { own[id] = mine }
        }
        requirementRules = RequirementRules(own: own, apps: apps)
        rows = Library.rows(apps: apps, catalogue: catalogue, installs: installs, installedVersions: versions, releases: releases,
                            downloads: downloads)
        breakdown = StorageMath.breakdown(installed: installedBlobs, apps: apps)
        volume = VolumeInfo.read(at: host.store.layout.blobRoot)
    }

    func open(_ row: AppRow) {
        guard let url = installedURLs[row.id] else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: App install and update (decisions D-c, D-d, D-f)

    /// Get / Update from the hero. A running app is asked to quit first.
    func requestInstall(_ row: AppRow) {
        guard installSweepDone, let release = row.release, !appOps.isBusy(row.id) else { return }
        let target: InstallTarget
        let isUpdate: Bool
        if let url = installedURLs[row.id] { target = .replace(url); isUpdate = true }
        else { target = .new(inDirectory: appOps.installer.newInstallDirectory()); isUpdate = false }
        let job = AppInstallCenter.Job(app: row.entry, release: release, target: target, isUpdate: isUpdate)
        if isUpdate, !NSRunningApplication.runningApplications(withBundleIdentifier: row.entry.bundleId).isEmpty {
            quitRequest = QuitRequest(job: job)
        } else {
            appOps.start(job)
        }
    }

    /// Quit & Update: asks the app to quit and waits up to 15 s; never forces it.
    func confirmQuit() {
        guard let request = quitRequest else { return }
        quitRequest = nil
        let job = request.job
        let id = job.app.bundleId
        appOps.waitForQuit(job)
        Task {
            for running in NSRunningApplication.runningApplications(withBundleIdentifier: id) { running.terminate() }
            let deadline = Date().addingTimeInterval(15)
            while !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty, Date() < deadline {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if appOps.state(for: job.app.appId) == nil { return }   // cancelled while waiting
            }
            if NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
                appOps.start(job)
            } else {
                appOps.fail(job.app.appId, "\(job.app.displayName) is still running. Quit it, then try again.")
            }
        }
    }

    private func finish(_ o: AppInstallCenter.Outcome) {
        let name = o.job.app.displayName, version = AppVersion.label(o.job.release.version)
        var entry = ActivityEntry(kind: .appInstall, result: .ok, title: "", bytes: o.job.release.size, duration: o.duration)
        switch o.result {
        case .ok(let r):
            justInstalled[o.job.app.bundleId] = InstalledApp(url: r.installedURL, version: o.job.release.version)
            entry.title = o.job.isUpdate ? "\(name) updated to \(version)" : "\(name) \(version) installed"
            var text = entry.title + "."
            if !r.oldBundleTrashed, let old = r.oldBundle { text += " The old version could not be moved to the Trash; it is at \(old.path)." }
            notice = Notice(style: r.oldBundleTrashed || r.oldBundle == nil ? .info : .warn, text: text, openAppId: o.job.app.appId)
        case .cancelled:
            entry.result = .cancelled; entry.title = "\(name) \(version) cancelled"
        case .failed(let m):
            entry.result = .failed; entry.error = m
            entry.title = "\(name) \(version) could not be \(o.job.isUpdate ? "updated" : "installed")"
        }
        record(entry)
        rebuild()
    }

    func openApp(id: String) {
        if let row = rows.first(where: { $0.id == id }) { open(row) }
    }

    // MARK: Model operations

    /// Get from an app's detail: the requirement is added for that app only (decision D-b).
    func get(_ model: ModelRow, variant: Variant, for app: AppEntry) {
        guard let entry = entry(model.modelId), !isDownloadingElsewhere(model.modelId) else { return }
        let minRelease = app.requirements.first { $0.modelId == model.modelId }?.minRelease ?? 1
        ops.submit(entry: entry, variant: variant, kind: .get, holders: [AppHolder(app: app.bundleId, minRelease: minRelease)])
    }

    /// Get from the Models view: every app that lists the model gets the requirement (decision D-b).
    func get(_ card: ModelCard, variant: Variant) {
        guard let apps, !isDownloadingElsewhere(card.modelId) else { return }
        let holders = ModelOperations.holders(modelId: card.modelId, apps: apps,
                                              fallbackApp: Bundle.main.bundleIdentifier ?? "com.exalandru.portal")
        ops.submit(entry: card.entry, variant: variant, kind: .get, holders: holders)
    }

    func switchVariant(modelId: String, from: Variant, to: Variant) {
        guard let entry = entry(modelId), from != to, !isDownloadingElsewhere(modelId) else { return }
        ops.submit(entry: entry, variant: to, kind: .change(from: from), holders: [])
    }

    func requestRemove(modelId: String) {
        guard let apps, !ops.isBusy(modelId),
              let plan = RemovalPlan.make(modelId: modelId, installs: installs, installed: installedBlobs,
                                          installedBundleIds: installedBundleIds, names: ModelUsage.names(apps: apps)),
              allCards.first(where: { $0.modelId == modelId })?.isLocked != true   // locked: nothing to confirm
        else { return }
        let name = entry(modelId)?.displayName ?? ModelsLibrary.namesOfModelsOutsideTheCatalogue[modelId] ?? modelId
        let icon = apps.apps.first { a in a.requirements.contains { $0.modelId == modelId } }?.appId
        removeRequest = RemoveRequest(plan: plan, displayName: name, iconAppId: icon)
    }

    func confirmRemove() {
        guard let req = removeRequest else { return }
        removeRequest = nil
        let began = Date()
        Task {
            do {
                let o = try await ModelOperations.remove(store: host.store, plan: req.plan)
                await reload()
                record(ActivityEntry(kind: .remove, result: .ok, title: ActivityText.removed(model: req.displayName),
                                     bytes: o.gc.removedBlobBytes, duration: Date().timeIntervalSince(began),
                                     modelId: req.plan.modelId))
                let freed = Library.formatBytes(o.gc.removedBlobBytes)
                if o.heldBy.isEmpty {
                    notice = Notice(style: .info, text: "Removed \(req.displayName) · freed \(freed)")
                } else {
                    notice = Notice(style: .warn, text: "Removed \(req.displayName) · freed \(freed). In use by \(o.heldBy.joined(separator: ", ")) — the rest is freed when it quits.")
                }
            } catch {
                await reload()
                record(ActivityEntry(kind: .remove, result: .failed, title: "\(req.displayName) could not be removed",
                                     error: OperationCenter.message(error), duration: Date().timeIntervalSince(began),
                                     modelId: req.plan.modelId))
                notice = Notice(style: .down, text: "Could not remove \(req.displayName): \(OperationCenter.message(error))")
            }
        }
    }

    #if DEBUG
    /// Debug builds only: `QP_DEBUG_LICENSE=published|converted` shows the license sheet without a real click-through
    /// model (no catalogue model is click-through today). Never compiled into `make app`.
    private func debugPreview() {
        let env = ProcessInfo.processInfo.environment
        switch env["QP_DEBUG_VIEW"] {
        case "activity": section = .activity
        case "models": section = .models
        case "settings": showSettings = true
        case "move": if let p = env["QP_DEBUG_MOVE_TARGET"] { prepareMove(to: URL(fileURLWithPath: p, isDirectory: true)) }
        default: break
        }
        if env["QP_DEBUG_UPDATE"] != nil {
            // QP_DEBUG_UPDATE=<appId> presses Update / Get of that app once its release is known (screenshots).
            let id = env["QP_DEBUG_UPDATE"]!
            Task {
                for _ in 0..<60 {
                    if let row = rows.first(where: { $0.id == id }), row.release != nil { selectedAppId = id; requestInstall(row); return }
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
        }
        if let id = env["QP_DEBUG_SELECT"] { selectedAppId = id }
        if let id = env["QP_DEBUG_CHANGELOG"] { selectedAppId = id; openChangelog(id) }
        if let s = env["QP_DEBUG_SECTION"], env["QP_DEBUG_VIEW"] == "models" { selectedSection = ModelSection(rawValue: s) }
        // QP_DEBUG_GET=<modelId>:<variant> starts a real download (screenshots of a running item).
        if let spec = env["QP_DEBUG_GET"]?.split(separator: ":"), spec.count == 2, let e = entry(String(spec[0])),
           let v = Variant(rawValue: String(spec[1])), let apps {
            ops.submit(entry: e, variant: v, kind: .get,
                       holders: ModelOperations.holders(modelId: e.modelId, apps: apps, fallbackApp: "com.exalandru.portal"))
        }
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

    // MARK: changelog

    func openChangelog(_ appId: String) {
        changelogAppId = appId
        loadChangelog()
    }

    func closeChangelog() { changelogAppId = nil }

    func loadChangelog() {
        guard let id = changelogAppId, let repo = apps?.apps.first(where: { $0.appId == id })?.githubRepo else { return }
        changelogState = .loading
        let client = releaseClient
        Task {
            let result = await client.allReleases(repo: repo)
            guard changelogAppId == id else { return }
            switch result {
            case .releases(let list): changelogState = .loaded(list)
            case .rateLimited(let reset):
                changelogState = .failed(reset.map { "GitHub rate limit reached. Try again after \($0.formatted(date: .omitted, time: .shortened))." }
                                         ?? "GitHub rate limit reached. Try again later.")
            case .network(let message): changelogState = .failed("Could not load the changelog: \(message)")
            }
        }
    }

    func showLicense(_ card: ModelCard) {
        licenseInfo = LicenseSheetContent(entry: card.entry, variant: card.installedVariant ?? card.variants.first?.variant ?? .q8)
    }
}
