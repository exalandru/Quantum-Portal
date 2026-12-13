import Foundation

/// Portal's own settings, kept in `UserDefaults`.
public struct PortalPreferences {
    public static let testVersionsKey = "testVersions"
    private let defaults: UserDefaults
    private let prereleaseBuild: Bool

    /// `prereleaseBuild`: the running Portal is itself a test version (`QuantumPrerelease` in its Info.plist).
    public init(defaults: UserDefaults = .standard, prereleaseBuild: Bool = PortalPreferences.runningIsPrerelease()) {
        self.defaults = defaults; self.prereleaseBuild = prereleaseBuild
    }
    public static func runningIsPrerelease(bundle: Bundle = .main) -> Bool {
        !((bundle.object(forInfoDictionaryKey: "QuantumPrerelease") as? String) ?? "").isEmpty
    }

    /// "Test versions": offer `-rc.N` pre-releases next to finals. By default a test version of the Portal offers them and a
    /// final does not (owner decision 2026-12-13); a stored choice is kept.
    public var testVersions: Bool {
        get { defaults.object(forKey: Self.testVersionsKey) as? Bool ?? prereleaseBuild }
        nonmutating set { defaults.set(newValue, forKey: Self.testVersionsKey) }
    }

    public var channel: ReleaseChannel { ReleaseChannel(testVersions: testVersions) }
}

/// Launch arguments that point a scratch run at fixtures instead of the owner's prefs, GitHub and Launch Services.
/// (cfprefsd ignores `CFFIXED_USER_HOME`, so preferences need their own suite.)
///
///     --defaults-suite <name>       preferences live in this UserDefaults suite, not the app's domain
///     --release-feed <dir>          GitHub answers come from <dir>/<repo>.latest.json (releases/latest) and
///                                   <dir>/<repo>.releases.json (releases list); a missing file is a 404.
///                                   The release cache goes to <dir>/cache.
///     --installed-versions <file>   JSON {"<bundleId>": "1.0.0-rc.1"}: those apps count as installed
public struct TestSeam: Sendable, Equatable {
    public var defaultsSuite: String?
    public var releaseFeed: URL?
    public var installedVersions: URL?

    public init(arguments: [String]) {
        func value(_ flag: String) -> String? {
            guard let i = arguments.firstIndex(of: flag), arguments.indices.contains(i + 1) else { return nil }
            return arguments[i + 1]
        }
        defaultsSuite = value("--defaults-suite")
        releaseFeed = value("--release-feed").map { URL(fileURLWithPath: $0, isDirectory: true) }
        installedVersions = value("--installed-versions").map { URL(fileURLWithPath: $0) }
    }

    public var userDefaults: UserDefaults { defaultsSuite.flatMap { UserDefaults(suiteName: $0) } ?? .standard }

    /// True while `--defaults-suite` is active: window frames and window state must then stay out of the standard domain.
    public var isolated: Bool { defaultsSuite != nil }

    /// State-restoration defaults registered (never written) in the standard domain while `isolated`.
    /// `ApplePersistenceIgnoreState` makes AppKit skip saved window state; `NSQuitAlwaysKeepsWindows` off keeps
    /// the windows from being reopened. Registration sits below any real value, so a run never stores these.
    public static var stateRestorationDefaults: [String: any Sendable] {
        ["ApplePersistenceIgnoreState": true, "NSQuitAlwaysKeepsWindows": false]
    }
}

/// Answers GitHub requests from files in a directory (see `TestSeam`).
public struct FileFeedFetcher: HTTPFetching {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }

    public func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = request.url else { throw URLError(.badURL) }
        // /repos/<owner>/<repo>/releases/latest  or  /repos/<owner>/<repo>/releases
        let parts = url.path.split(separator: "/").map(String.init)
        var status = 404
        var body = Data()
        if parts.count >= 4, parts[0] == "repos", parts[3] == "releases" {
            let file = directory.appendingPathComponent("\(parts[2]).\(parts.count == 5 && parts[4] == "latest" ? "latest" : "releases").json")
            if let data = try? Data(contentsOf: file) { status = 200; body = data }
        }
        return (body, HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/2", headerFields: nil)!)
    }
}

/// Apps "installed" per a JSON file (see `TestSeam`).
public struct FixtureAppLocator: AppLocator {
    private let versions: [String: String]
    public init?(file: URL) {
        guard let data = try? Data(contentsOf: file), let map = try? JSONDecoder().decode([String: String].self, from: data) else { return nil }
        versions = map
    }
    public func locate(bundleId: String) -> InstalledApp? {
        versions[bundleId].map { InstalledApp(url: URL(fileURLWithPath: "/Applications/\(bundleId).fixture.app"), version: $0) }
    }
}
