import Foundation

/// One finished operation in the Activity list (decision D-a). Never holds a token.
public struct ActivityEntry: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable { case get, change, remove, moveStore, catalogueRefresh, appInstall }
    public enum Result: String, Codable, Sendable { case ok, failed, cancelled }

    public var id: UUID
    public var kind: Kind
    public var result: Result
    public var title: String
    /// Error text of a failed operation (kept with the row, next to Retry).
    public var error: String?
    public var bytes: Int64?
    public var duration: Double
    public var finishedAt: Date
    /// What Retry needs: model id, target variant, and for `change` the variant switched from.
    public var modelId: String?
    public var variant: String?
    public var fromVariant: String?

    public init(id: UUID = UUID(), kind: Kind, result: Result, title: String, error: String? = nil, bytes: Int64? = nil,
                duration: Double = 0, finishedAt: Date = Date(), modelId: String? = nil, variant: String? = nil,
                fromVariant: String? = nil) {
        self.id = id; self.kind = kind; self.result = result; self.title = title; self.error = error
        self.bytes = bytes; self.duration = duration; self.finishedAt = finishedAt
        self.modelId = modelId; self.variant = variant; self.fromVariant = fromVariant
    }

    public var canRetry: Bool { result == .failed && (kind == .get || kind == .change) && modelId != nil && variant != nil }
}

/// History of finished operations, newest first, capped (decision D-a).
public struct ActivityLog: Sendable, Equatable {
    public static let cap = 200
    public private(set) var entries: [ActivityEntry]

    public init(entries: [ActivityEntry] = []) {
        self.entries = Array(entries.sorted { $0.finishedAt > $1.finishedAt }.prefix(Self.cap))
    }

    /// Adds `entry` in its place by time (newest first; an equal time goes in front) and drops the oldest beyond the cap.
    public mutating func record(_ entry: ActivityEntry) {
        let index = entries.firstIndex { $0.finishedAt <= entry.finishedAt } ?? entries.count
        entries.insert(entry, at: index)
        if entries.count > Self.cap { entries.removeLast(entries.count - Self.cap) }
    }

    public mutating func remove(_ id: UUID) { entries.removeAll { $0.id == id } }
}

/// `activity.json` in the Portal's own Application Support directory.
public enum ActivityStore {
    public static let schema = "quantum-portal-activity/1"

    struct File: Codable { var schema: String; var entries: [ActivityEntry] }

    /// `~/Library/Application Support/com.exalandru.portal/activity.json`
    public static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("com.exalandru.portal", isDirectory: true).appendingPathComponent("activity.json")
    }

    static func coder() -> (JSONEncoder, JSONDecoder) {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return (e, d)
    }

    /// Missing file → empty log. A file that cannot be decoded (or has another schema) → empty log; the bad file is
    /// kept as `activity.json.bad` (replacing an older one).
    public static func load(from url: URL) -> ActivityLog {
        guard let data = try? Data(contentsOf: url) else { return ActivityLog() }
        if let file = try? coder().1.decode(File.self, from: data), file.schema == schema {
            return ActivityLog(entries: file.entries)
        }
        let bad = url.appendingPathExtension("bad")
        let fm = FileManager.default
        try? fm.removeItem(at: bad)
        try? fm.moveItem(at: url, to: bad)
        return ActivityLog()
    }

    public static func save(_ log: ActivityLog, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try coder().0.encode(File(schema: schema, entries: log.entries))
        try data.write(to: url, options: .atomic)
    }
}

/// Wording of the history rows.
public enum ActivityText {
    public static func variantLabel(_ v: String?) -> String { (v == nil || v == "native") ? "" : " \(v!)" }

    public static func joined(_ names: [String]) -> String {
        names.count <= 1 ? (names.first ?? "") : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    public static func got(model: String, variant: String, apps: [String]) -> String {
        "\(model)\(variantLabel(variant)) installed" + (apps.isEmpty ? "" : " for \(joined(apps))")
    }

    public static func switched(model: String, from: String, to: String) -> String { "\(model) switched from \(from) to \(to)" }
    public static func removed(model: String) -> String { "\(model) removed" }
    public static func moved(to path: String) -> String { "Model files moved to \(path)" }
    /// "13 s", "2 min 5 s", "1 h 3 min"; under a second → "<1 s".
    public static func duration(_ seconds: Double) -> String {
        let t = Int(seconds.rounded())
        if seconds < 1 { return "<1 s" }
        if t < 60 { return "\(t) s" }
        if t < 3600 { return t % 60 == 0 ? "\(t / 60) min" : "\(t / 60) min \(t % 60) s" }
        return t % 3600 / 60 == 0 ? "\(t / 3600) h" : "\(t / 3600) h \(t % 3600 / 60) min"
    }

    public static let catalogueFailed = "Catalogue refresh failed"
}
