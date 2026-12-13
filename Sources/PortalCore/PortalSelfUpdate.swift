import Foundation
import QuantumUpdates

/// Portal's own update notice: the same `QuantumUpdates` notifier the four apps use, pointed at Portal's repository.
/// Portal never installs itself: the notice opens the release page in the browser.
public enum PortalSelfUpdate {
    public static let app = UpdateApp(id: "portal", repo: "Quantum-Portal",
                                      downloadPage: URL(string: "https://github.com/exalandru/Quantum-Portal/releases/latest")!)

    /// The page of one release (`releases/tag/<tag>`).
    public static func releasePage(for update: AvailableUpdate) -> URL {
        let tag = update.tag.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? update.tag
        return URL(string: "https://github.com/\(UpdateApp.owner)/\(app.repo)/releases/tag/\(tag)") ?? app.downloadPage
    }

    /// The sentence of the notice, as the apps say it ("Quantum Image Studio X is available").
    public static func noticeText(_ update: AvailableUpdate) -> String {
        "Quantum Portal \(AppVersion.label(update.version.description)) is available"
    }

    /// Answers every request as offline: the fixture runs (`--release-feed`) must never reach GitHub.
    public struct OfflineHTTP: UpdateHTTP {
        public init() {}
        public func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) { throw URLError(.notConnectedToInternet) }
    }

    /// The notifier of the running Portal. `running` nil (a `swift run` binary without a version) never notifies. The check,
    /// its daily throttle and the remembered tags live in `state`; `http` is GitHub in production and a fake in tests.
    /// `portal: .absent`: Portal is the app being updated, so the notice never "opens Quantum Portal".
    @MainActor
    public static func notifier(running: SemanticVersion?, state: any UpdateStateStore, http: any UpdateHTTP,
                                testVersions: Bool) -> UpdateNotifier {
        let checker = running.map { UpdateChecker(app: app, running: $0, store: state, http: http) }
        let notifier = UpdateNotifier(app: app, checker: checker, portal: .absent)
        notifier.testVersions = testVersions
        return notifier
    }

    /// The running Portal's version from its Info.plist (`1.0.0` plus the `QuantumPrerelease` marker).
    public static func runningVersion(bundle: Bundle = .main) -> SemanticVersion? {
        SemanticVersion.running(shortVersion: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                                prerelease: bundle.object(forInfoDictionaryKey: "QuantumPrerelease") as? String)
    }
}
