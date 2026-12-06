import Foundation
import QuantumStore

/// `apps.json`, schema `quantum-apps/1` (spec §3.4).
public struct AppsCatalogue: VersionedDocument, Hashable {
    public static let schemaIdentifier = "quantum-apps/1"
    public var schema: String
    public var sequence: Int
    public var generatedAt: String
    public var apps: [AppEntry]

    public init(schema: String = AppsCatalogue.schemaIdentifier, sequence: Int, generatedAt: String, apps: [AppEntry]) {
        self.schema = schema; self.sequence = sequence; self.generatedAt = generatedAt; self.apps = apps
    }
}

public struct AppEntry: Codable, Sendable, Hashable {
    public var appId: String
    public var bundleId: String
    public var displayName: String
    public var summary: String
    public var requirements: [AppRequirement]
    public var release: AppRelease?

    public init(appId: String, bundleId: String, displayName: String, summary: String,
                requirements: [AppRequirement], release: AppRelease? = nil) {
        self.appId = appId; self.bundleId = bundleId; self.displayName = displayName
        self.summary = summary; self.requirements = requirements; self.release = release
    }
}

public struct AppRelease: Codable, Sendable, Hashable {
    public var version: String
    public var channel: String
    public var minMacOS: String
    public var asset: AppAsset
    public var notes: String?
    public var publishedAt: String?

    public init(version: String, channel: String, minMacOS: String, asset: AppAsset,
                notes: String? = nil, publishedAt: String? = nil) {
        self.version = version; self.channel = channel; self.minMacOS = minMacOS
        self.asset = asset; self.notes = notes; self.publishedAt = publishedAt
    }
}

public struct AppAsset: Codable, Sendable, Hashable {
    public var url: String
    public var sha256: String
    public var bytes: Int64
    public init(url: String, sha256: String, bytes: Int64) { self.url = url; self.sha256 = sha256; self.bytes = bytes }
}

public enum AppsError: Error, Equatable, Sendable {
    case notCanonical
    case malformed(String)
    case unsupportedSchema(String)
    case invalidSequence(Int)
    case invalidAppId(String)
    case duplicateAppId(String)
    case duplicateBundleId(String)
    case invalidBundleId(appId: String)
    case invalidRequirement(appId: String, detail: String)
    case invalidRelease(appId: String, detail: String)
    case assetHostNotAllowed(appId: String, url: String)
    case missingResource(String)
}

extension AppsCatalogue {
    public static let assetURLPrefix = "https://github.com/exalandru/quantum-releases/releases/download/"

    /// Decodes fetched or bundled bytes: the bytes must be canonical JSON (spec §2.3), the schema known,
    /// every rule of §3.4 satisfied.
    public static func decodeCanonical(_ data: Data) throws -> AppsCatalogue {
        let tree: JSONValue
        do { tree = try JSONValue(jsonData: data) } catch { throw AppsError.notCanonical }
        guard CanonicalJSON.encode(tree) == data else { throw AppsError.notCanonical }
        let catalogue: AppsCatalogue
        do { catalogue = try AppsCatalogue.decode(from: data) }
        catch let FormatError.unsupportedSchema(s) { throw AppsError.unsupportedSchema(s) }
        catch { throw AppsError.malformed(String(describing: error)) }
        try catalogue.validate()
        return catalogue
    }

    /// The copy of `releases/apps.json` bundled in PortalCore (dev fallback, spec §3.4).
    public static func bundled() throws -> AppsCatalogue {
        guard let url = Bundle.module.url(forResource: "apps", withExtension: "json") else {
            throw AppsError.missingResource("apps.json")
        }
        return try decodeCanonical(try Data(contentsOf: url))
    }

    public func validate() throws {
        guard schema == Self.schemaIdentifier else { throw AppsError.unsupportedSchema(schema) }
        guard sequence >= 1 else { throw AppsError.invalidSequence(sequence) }
        var appIds = Set<String>(), bundleIds = Set<String>()
        for app in apps {
            guard Self.isValidAppId(app.appId) else { throw AppsError.invalidAppId(app.appId) }
            guard appIds.insert(app.appId).inserted else { throw AppsError.duplicateAppId(app.appId) }
            guard !app.bundleId.isEmpty, bundleIds.insert(app.bundleId).inserted else {
                throw AppsError.duplicateBundleId(app.bundleId)
            }
            var models = Set<String>()
            for r in app.requirements {
                guard Self.isValidModelId(r.modelId) else {
                    throw AppsError.invalidRequirement(appId: app.appId, detail: "modelId \(r.modelId)")
                }
                guard models.insert(r.modelId).inserted else {
                    throw AppsError.invalidRequirement(appId: app.appId, detail: "duplicate modelId \(r.modelId)")
                }
                guard r.minRelease >= 1 else {
                    throw AppsError.invalidRequirement(appId: app.appId, detail: "minRelease \(r.minRelease)")
                }
            }
            if let release = app.release { try Self.validate(release, appId: app.appId) }
        }
    }

    private static func validate(_ release: AppRelease, appId: String) throws {
        guard DottedVersion(release.version) != nil else {
            throw AppsError.invalidRelease(appId: appId, detail: "version \(release.version)")
        }
        guard DottedVersion(release.minMacOS) != nil else {
            throw AppsError.invalidRelease(appId: appId, detail: "minMacOS \(release.minMacOS)")
        }
        let a = release.asset
        guard a.url.hasPrefix(assetURLPrefix), let comps = URLComponents(string: a.url),
              comps.scheme == "https", comps.host == "github.com", comps.user == nil, comps.password == nil,
              comps.port == nil, comps.query == nil, comps.fragment == nil,
              !a.url.contains("/../"), a.url.count > assetURLPrefix.count
        else { throw AppsError.assetHostNotAllowed(appId: appId, url: a.url) }
        guard a.sha256.utf8.count == 64,
              a.sha256.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) })
        else { throw AppsError.invalidRelease(appId: appId, detail: "sha256") }
        guard a.bytes > 0 else { throw AppsError.invalidRelease(appId: appId, detail: "bytes") }
    }

    /// `[a-z0-9-]+`, checked on bytes.
    static func isValidAppId(_ s: String) -> Bool {
        !s.isEmpty && s.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x7A) || $0 == 0x2D }
    }

    /// Same rule as the store: `^[a-z0-9][a-z0-9.-]{1,63}$`.
    static func isValidModelId(_ s: String) -> Bool {
        let b = Array(s.utf8)
        guard b.count >= 2, b.count <= 64 else { return false }
        func alnum(_ c: UInt8) -> Bool { (c >= 0x30 && c <= 0x39) || (c >= 0x61 && c <= 0x7A) }
        return alnum(b[0]) && b.dropFirst().allSatisfy { alnum($0) || $0 == 0x2E || $0 == 0x2D }
    }
}
