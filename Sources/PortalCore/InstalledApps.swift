import AppKit
import Foundation

/// An app bundle found on this Mac.
public struct InstalledApp: Sendable, Hashable {
    public var url: URL
    /// `1.1.0` or `1.1.0-rc.1` (see `AppVersion.installedString`).
    public var version: String?
    public init(url: URL, version: String?) { self.url = url; self.version = version }
}

public protocol AppLocator: Sendable {
    func locate(bundleId: String) -> InstalledApp?
}

/// Production locator: Launch Services (`NSWorkspace`). Prefers a bundle under `/Applications`.
public struct WorkspaceAppLocator: AppLocator {
    public init() {}

    public func locate(bundleId: String) -> InstalledApp? {
        let urls = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleId)
        guard let url = urls.first(where: { $0.path.hasPrefix("/Applications/") }) ?? urls.first else { return nil }
        // The Info.plist is read from disk each time: `Bundle(url:)` caches and would report a replaced bundle's old version.
        let plist = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist"))
        let version = AppVersion.installedString(plist: plist)   // 1.1.0, or 1.1.0-rc.1 with QuantumPrerelease
        return InstalledApp(url: url, version: version)
    }
}
