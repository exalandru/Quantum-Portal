import AppKit
import Observation
import PortalCore

/// Live state of the app installs and updates (decision D-c, D-d). The work is `PortalCore.AppInstaller`.
@MainActor
@Observable
final class AppInstallCenter {
    enum Phase: Equatable {
        case waitingForQuit
        case running(InstallStage)
        case cancelling
        case failed(String)
    }

    struct State: Equatable {
        var phase: Phase
        var version: String
        var isUpdate: Bool
        var done: Int64 = 0
        var total: Int64 = 0
        var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
    }

    struct Job: Sendable {
        var app: AppEntry
        var release: AppRelease
        var target: InstallTarget
        var isUpdate: Bool
    }

    struct Outcome: Sendable {
        enum Result: Sendable { case ok(InstallResult), failed(String), cancelled }
        var job: Job
        var result: Result
        var duration: Double
    }

    private(set) var states: [String: State] = [:]   // by appId
    @ObservationIgnored var onOutcome: (@MainActor (Outcome) -> Void)?
    @ObservationIgnored let installer: AppInstaller
    @ObservationIgnored private var jobs: [String: Job] = [:]
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]

    init(installer: AppInstaller) { self.installer = installer }

    func state(for appId: String) -> State? { states[appId] }

    func isBusy(_ appId: String) -> Bool {
        guard let s = states[appId] else { return false }
        if case .failed = s.phase { return false }
        return true
    }

    /// Installs or updates being worked on (Activity count).
    var running: [(appId: String, state: State, job: Job)] {
        states.compactMap { id, s in
            if case .failed = s.phase { return nil }
            return jobs[id].map { (appId: id, state: s, job: $0) }
        }.sorted { $0.appId < $1.appId }
    }

    func displayName(_ appId: String) -> String { jobs[appId]?.app.displayName ?? appId }

    /// The user was asked to quit the app; the install begins when it has quit.
    func waitForQuit(_ job: Job) {
        jobs[job.app.appId] = job
        states[job.app.appId] = State(phase: .waitingForQuit, version: job.release.version, isUpdate: job.isUpdate)
    }

    func fail(_ appId: String, _ message: String) {
        guard let job = jobs[appId] else { return }
        states[appId] = State(phase: .failed(message), version: job.release.version, isUpdate: job.isUpdate)
    }

    func start(_ job: Job) {
        let id = job.app.appId
        guard !isBusy(id) || states[id]?.phase == .waitingForQuit else { return }
        jobs[id] = job
        states[id] = State(phase: .running(.downloading), version: job.release.version, isUpdate: job.isUpdate, total: job.release.size)
        let installer = installer
        tasks[id] = Task { @MainActor [weak self] in
            let throttle = Throttle(interval: 0.1)
            let progress: @Sendable (InstallProgress2) -> Void = { p in
                if p.stage == .downloading, !throttle.pass(), p.done < p.total { return }
                Task { @MainActor in self?.apply(p, id: id) }
            }
            let began = Date()
            let result: Outcome.Result
            do {
                result = .ok(try await installer.install(app: job.app, release: job.release, target: job.target, progress: progress))
            } catch is CancellationError {
                result = .cancelled
            } catch {
                result = Task.isCancelled ? .cancelled : .failed(Self.message(error))
            }
            guard let self else { return }
            self.tasks.removeValue(forKey: id)
            switch result {
            case .failed(let m): self.states[id] = State(phase: .failed(m), version: job.release.version, isUpdate: job.isUpdate)
            default: self.states.removeValue(forKey: id); self.jobs.removeValue(forKey: id)
            }
            self.onOutcome?(Outcome(job: job, result: result, duration: Date().timeIntervalSince(began)))
        }
    }

    func cancel(_ appId: String) {
        if let t = tasks[appId] {
            states[appId]?.phase = .cancelling
            t.cancel()
        } else {
            states.removeValue(forKey: appId); jobs.removeValue(forKey: appId)   // dismiss a failed row or a quit wait
        }
    }

    func retry(_ appId: String) {
        guard let job = jobs[appId], case .failed = states[appId]?.phase else { return }
        states.removeValue(forKey: appId)
        start(job)
    }

    private func apply(_ p: InstallProgress2, id: String) {
        guard var s = states[id], case .running = s.phase else { return }
        s.phase = .running(p.stage)
        if p.stage == .downloading { s.done = p.done; s.total = max(p.total, s.total) }
        states[id] = s
    }

    static func message(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? (error as? URLError)?.localizedDescription ?? "\(error)"
    }

    /// Caption of a running install.
    static func caption(_ s: State) -> String {
        switch s.phase {
        case .waitingForQuit: return "Waiting for the app to quit\u{2026}"
        case .cancelling: return "Cancelling\u{2026}"
        case .failed(let m): return m
        case .running(let stage):
            switch stage {
            case .downloading:
                return s.total == 0 ? "Starting\u{2026}" : "\(Library.formatBytes(s.done)) of \(Library.formatBytes(s.total))"
            case .verifying: return "Checking the download\u{2026}"
            case .copying: return "Checking the app and copying it\u{2026}"
            case .replacing: return "Replacing the app\u{2026}"
            }
        }
    }
}

#if DEBUG
/// Debug builds only (`QP_DEBUG_DOWNLOAD_DELAY=<ms per 256 KB>`): slows the real download so a screenshot can catch progress.
struct SlowDMGDownloader: DMGDownloading {
    let inner: any DMGDownloading
    let millisecondsPerChunk: UInt64
    func download(_ url: URL, to part: URL, expectedSize: Int64, progress: @Sendable (Int64, Int64) -> Void) async throws {
        // Download in the real way, then replay the progress slowly (the bytes are already on disk).
        try await inner.download(url, to: part, expectedSize: expectedSize) { _, _ in }
        var done: Int64 = 0
        while done < expectedSize {
            try Task.checkCancellation()
            try await Task.sleep(nanoseconds: millisecondsPerChunk * 1_000_000)
            done = min(expectedSize, done + 262_144)
            progress(done, expectedSize)
        }
    }
}
#endif
