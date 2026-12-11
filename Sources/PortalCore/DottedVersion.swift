import Foundation

/// A numeric dotted version (`1.10.0`). Trailing zero components do not matter: `1.0 == 1.0.0`.
public struct DottedVersion: Sendable, Hashable, Comparable, CustomStringConvertible {
    public let components: [Int]
    public let description: String

    /// nil unless the string is 1…6 components of plain decimal digits separated by dots.
    public init?(_ string: String) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...6).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }), let n = Int(part) else { return nil }
            numbers.append(n)
        }
        self.components = numbers
        self.description = string
    }

    private var trimmed: [Int] {
        var c = components
        while c.count > 1, c.last == 0 { c.removeLast() }
        return c
    }

    public static func == (a: DottedVersion, b: DottedVersion) -> Bool { a.trimmed == b.trimmed }
    public func hash(into hasher: inout Hasher) { hasher.combine(trimmed) }

    public static func < (a: DottedVersion, b: DottedVersion) -> Bool {
        let x = a.trimmed, y = b.trimmed
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p < q }
        }
        return false
    }
}

/// A release version: a numeric core plus an optional `-rc.N` pre-release (ADR 0005 amendment).
/// Order follows semver: `1.1.0-rc.1 < 1.1.0-rc.2 < 1.1.0`; the RC number compares numerically.
/// Only `rc.N` is a known pre-release label; anything else (`-beta.1`, `-rc`, `-rc.x`) does not parse.
public struct AppVersion: Sendable, Hashable, Comparable, CustomStringConvertible {
    public let core: DottedVersion
    /// The N of `-rc.N`; nil for a final release.
    public let rc: Int?

    public init(core: DottedVersion, rc: Int? = nil) { self.core = core; self.rc = rc }

    /// `1.1.0` or `1.1.0-rc.1` (a leading `v` is the caller's to strip).
    public init?(_ string: String) {
        guard let dash = string.firstIndex(of: "-") else {
            guard let c = DottedVersion(string) else { return nil }
            self.init(core: c); return
        }
        guard let c = DottedVersion(String(string[..<dash])) else { return nil }
        let tail = string[string.index(after: dash)...]
        guard tail.hasPrefix("rc.") else { return nil }
        let digits = tail.dropFirst(3)
        guard !digits.isEmpty, digits.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }), let n = Int(digits) else { return nil }
        self.init(core: c, rc: n)
    }

    /// Info.plist key the suite apps set to `rc.N` in a release-candidate build (absent or empty = final).
    public static let prereleaseInfoKey = "QuantumPrerelease"

    /// The version string of an app bundle's Info.plist: `1.1.0` or `1.1.0-rc.1`. nil without a short version.
    public static func installedString(plist: NSDictionary?) -> String? {
        guard let short = plist?["CFBundleShortVersionString"] as? String else { return nil }
        let pre = (plist?[prereleaseInfoKey] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return pre.isEmpty ? short : "\(short)-\(pre)"
    }

    public var isPrerelease: Bool { rc != nil }

    /// `1.1.0-rc.1`, as in the tag.
    public var description: String { core.description + (rc.map { "-rc.\($0)" } ?? "") }

    /// `1.1.0 RC 1` for the version chip; finals are unchanged.
    public var label: String { core.description + (rc.map { " RC \($0)" } ?? "") }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        if a.core != b.core { return a.core < b.core }
        switch (a.rc, b.rc) {
        case (nil, _): return false          // a final is never below anything of its own core
        case (.some, nil): return true
        case (.some(let x), .some(let y)): return x < y
        }
    }

    /// Display text for any version string Portal holds; unparseable strings are shown as they are.
    public static func label(_ string: String) -> String { AppVersion(string)?.label ?? string }
}

/// Which GitHub releases of an app Portal considers: finals only, or finals and `-rc.N` pre-releases.
public enum ReleaseChannel: Sendable, Hashable {
    case final
    case includingPrereleases
    public init(testVersions: Bool) { self = testVersions ? .includingPrereleases : .final }
}
