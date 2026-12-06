import AppKit
import Observation
import PortalCore
import QuantumStore

struct LicenseRequest: Identifiable {
    let id: UUID
    let content: LicenseSheetContent
}

/// Live state of the model downloads (decision D-e). Scheduling rules live in `PortalCore.OperationScheduler`;
/// the store does the work (`ModelOperations` → `ModelStore.install`).
@MainActor
@Observable
final class OperationCenter {
    enum Kind: Sendable, Equatable { case get, change(from: Variant) }
    enum Phase: Equatable { case queued, running, cancelling, failed(String) }

    struct Job: Sendable {
        var key: ModelKey
        var entry: CatalogueEntry
        var kind: Kind
        var holders: [AppHolder]
    }

    struct State: Equatable {
        var phase: Phase
        var kind: Kind
        var done: Int64 = 0
        var total: Int64 = 0
        var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
    }

    /// What the Activity history records when an operation ends.
    struct Outcome: Sendable {
        enum Result: Sendable { case ok, failed(String), cancelled }
        var job: Job
        var result: Result
        var bytes: Int64
        var duration: Double
    }

    private(set) var states: [ModelKey: State] = [:]
    private(set) var licenseRequests: [LicenseRequest] = []
    /// Called on the main actor after every operation ended (success, failure, cancel).
    @ObservationIgnored var onFinished: (@MainActor () async -> Void)?
    /// Called on the main actor with the result of every operation that ran (not for declined licenses).
    @ObservationIgnored var onOutcome: (@MainActor (Outcome) -> Void)?

    @ObservationIgnored private let store: ModelStore
    @ObservationIgnored private let transport: any BlobTransport
    @ObservationIgnored private var scheduler = OperationScheduler(maxConcurrent: 2)
    @ObservationIgnored private var jobs: [ModelKey: Job] = [:]
    @ObservationIgnored private var tasks: [ModelKey: Task<Void, Never>] = [:]
    @ObservationIgnored private var continuations: [UUID: CheckedContinuation<Bool, Never>] = [:]
    @ObservationIgnored private var activity: NSObjectProtocol?

    init(store: ModelStore, transport: any BlobTransport = URLSessionTransport()) {
        self.store = store
        self.transport = transport
    }

    // MARK: Queries

    /// The operation of a model (any variant), if one is queued, running or failed.
    func state(for modelId: String) -> (key: ModelKey, state: State)? {
        states.first { $0.key.modelId == modelId }.map { ($0.key, $0.value) }
    }

    /// Name of the model of a queued / running / failed operation.
    func displayName(for key: ModelKey) -> String { jobs[key]?.entry.displayName ?? key.modelId }

    /// Operations that are queued, running or being cancelled, in start order of the keys' names (stable).
    var running: [(key: ModelKey, state: State)] {
        states.filter { if case .failed = $0.value.phase { return false }; return true }
            .map { (key: $0.key, state: $0.value) }
            .sorted { ($0.key.modelId, $0.key.variant.rawValue) < ($1.key.modelId, $1.key.variant.rawValue) }
    }

    func isBusy(_ modelId: String) -> Bool {
        guard let s = state(for: modelId)?.state else { return false }
        if case .failed = s.phase { return false }
        return true
    }

    var activeCount: Int { states.values.filter { if case .failed = $0.phase { return false }; return true }.count }

    // MARK: Commands

    func submit(entry: CatalogueEntry, variant: Variant, kind: Kind, holders: [AppHolder]) {
        let key = ModelKey(modelId: entry.modelId, variant: variant)
        guard !isBusy(entry.modelId) else { return }   // one in-flight operation per model
        for k in states.keys where k.modelId == key.modelId { states.removeValue(forKey: k); jobs.removeValue(forKey: k) }
        let job = Job(key: key, entry: entry, kind: kind, holders: holders)
        jobs[key] = job
        switch scheduler.enqueue(key) {
        case .started: start(job)
        case .queued: states[key] = State(phase: .queued, kind: kind)
        case .duplicate: break
        }
    }

    func cancel(_ key: ModelKey) {
        switch scheduler.cancel(key) {
        case .wasQueued:
            states.removeValue(forKey: key); jobs.removeValue(forKey: key)
        case .wasRunning:
            states[key]?.phase = .cancelling
            tasks[key]?.cancel()
        case .unknown:
            states.removeValue(forKey: key); jobs.removeValue(forKey: key)   // dismiss a failed row
        }
    }

    func retry(_ key: ModelKey) {
        guard let job = jobs[key], case .failed = states[key]?.phase else { return }
        states.removeValue(forKey: key)
        submit(entry: job.entry, variant: job.key.variant, kind: job.kind, holders: job.holders)
    }

    // MARK: License sheet

    func resolveLicense(_ id: UUID, accepted: Bool) {
        guard let c = continuations.removeValue(forKey: id) else { return }
        licenseRequests.removeAll { $0.id == id }
        c.resume(returning: accepted)
    }

    private func askLicense(_ prompt: LicensePrompt, entry: CatalogueEntry) async -> Bool {
        let id = UUID()
        let content = LicenseSheetContent(prompt: prompt, entry: entry)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                continuations[id] = c
                licenseRequests.append(LicenseRequest(id: id, content: content))
                if Task.isCancelled { resolveLicense(id, accepted: false) }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.resolveLicense(id, accepted: false) }
        }
    }

    // MARK: Execution

    private func start(_ job: Job) {
        states[job.key] = State(phase: .running, kind: job.kind)
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Downloading models")
        }
        tasks[job.key] = Task { @MainActor [weak self] in await self?.execute(job) }
    }

    private func execute(_ job: Job) async {
        let key = job.key
        let throttle = Throttle(interval: 0.1)
        let progress: @Sendable (InstallProgress) -> Void = { [weak self] p in
            guard throttle.pass() else { return }
            Task { @MainActor in self?.apply(p, to: key) }
        }
        let accept: @Sendable (LicensePrompt) async -> Bool = { [weak self] prompt in
            guard let self else { return false }
            return await self.askLicense(prompt, entry: job.entry)
        }
        enum Result { case done, declined, cancelled, failed(String) }
        let began = Date()
        var result = Result.done
        do {
            switch job.kind {
            case .get:
                let o = try await ModelOperations.get(store: store, entry: job.entry, variant: key.variant, holders: job.holders,
                                                      transport: transport, acceptLicense: accept, progress: progress)
                if o == .declined { result = .declined }
            case .change(let from):
                let r = try await ModelOperations.changeVariant(store: store, entry: job.entry, from: from, to: key.variant,
                                                                transport: transport, acceptLicense: accept, progress: progress)
                if r.outcome == .declined { result = .declined }
            }
        } catch {
            result = Task.isCancelled || error is CancellationError ? .cancelled : .failed(Self.message(error))
        }
        let finalState = states[key]
        let outcome: Outcome.Result?
        switch result {
        case .done: outcome = .ok
        case .declined: outcome = nil
        case .cancelled: outcome = .cancelled
        case .failed(let m): outcome = .failed(m)
        }
        if let outcome {
            onOutcome?(Outcome(job: job, result: outcome, bytes: finalState?.total ?? 0, duration: Date().timeIntervalSince(began)))
        }
        switch result {
        case .failed(let m): states[key] = State(phase: .failed(m), kind: job.kind)
        default: states.removeValue(forKey: key); jobs.removeValue(forKey: key)
        }
        tasks.removeValue(forKey: key)
        let next = scheduler.finish(key)
        if scheduler.running.isEmpty, let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
        for k in next { if let j = jobs[k] { start(j) } }
        await onFinished?()
    }

    private func apply(_ p: InstallProgress, to key: ModelKey) {
        guard var s = states[key], s.phase == .running else { return }
        s.done = p.bytesDone; s.total = p.bytesTotal
        states[key] = s
    }

    static func message(_ error: Error) -> String {
        if let e = error as? StoreError { return "\(e)" }
        if let e = error as? URLError { return e.localizedDescription }
        return (error as? LocalizedError)?.errorDescription ?? "\(error)"
    }
}

/// Lets one value through per `interval` (progress callbacks fire per 64 KB chunk).
final class Throttle: @unchecked Sendable {
    private let lock = NSLock()
    private var last: UInt64 = 0
    private let interval: UInt64
    init(interval: Double) { self.interval = UInt64(interval * 1_000_000_000) }
    func pass() -> Bool {
        lock.lock(); defer { lock.unlock() }
        let now = DispatchTime.now().uptimeNanoseconds
        guard now &- last >= interval else { return false }
        last = now
        return true
    }
}
