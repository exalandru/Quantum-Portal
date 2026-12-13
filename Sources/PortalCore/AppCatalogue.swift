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
    /// One-line tagline.
    public var summary: String
    /// A few sentences about the app.
    public var description: String
    /// Page of the app on `AppsCatalogue.websitePrefix`.
    public var website: String
    /// Repository of the GitHub owner `AppsCatalogue.githubOwner` that publishes the app's releases.
    public var githubRepo: String
    public var requirements: [AppRequirement]

    public init(appId: String, bundleId: String, displayName: String, summary: String,
                description: String = "", website: String = "https://www.exalandru.com/",
                githubRepo: String, requirements: [AppRequirement]) {
        self.appId = appId; self.bundleId = bundleId; self.displayName = displayName
        self.summary = summary; self.description = description; self.website = website; self.githubRepo = githubRepo; self.requirements = requirements
    }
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
    case invalidDescription(appId: String)
    case invalidWebsite(appId: String, website: String)
    case invalidRequirement(appId: String, detail: String)
    case invalidGithubRepo(appId: String, repo: String)
    case duplicateGithubRepo(String)
    case missingResource(String)
}

extension AppsCatalogue {
    /// The GitHub owner of every app repository: a Portal constant, never data (spec §3.4).
    public static let githubOwner = "exalandru"
    /// Team ID the apps must be signed with: the team of the Developer ID this Portal is itself signed with (ADR 0005).
    /// A Portal that is not Developer ID signed (an ad-hoc test version, a development build) has none and accepts any
    /// valid signature, ad-hoc included (the interim rule). Read from the running code's own signature, never from data.
    public static let requiredTeamID: String? = SuiteSignature.ownDeveloperIDTeam()
    /// Every app page lives under this prefix (a Portal constant, never data).
    public static let websitePrefix = "https://www.exalandru.com/"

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
        var appIds = Set<String>(), bundleIds = Set<String>(), repos = Set<String>()
        for app in apps {
            guard Self.isValidAppId(app.appId) else { throw AppsError.invalidAppId(app.appId) }
            guard appIds.insert(app.appId).inserted else { throw AppsError.duplicateAppId(app.appId) }
            guard !app.bundleId.isEmpty, bundleIds.insert(app.bundleId).inserted else {
                throw AppsError.duplicateBundleId(app.bundleId)
            }
            guard !app.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AppsError.invalidDescription(appId: app.appId)
            }
            guard Self.isValidWebsite(app.website) else {
                throw AppsError.invalidWebsite(appId: app.appId, website: app.website)
            }
            guard Self.isValidRepo(app.githubRepo) else {
                throw AppsError.invalidGithubRepo(appId: app.appId, repo: app.githubRepo)
            }
            guard repos.insert(app.githubRepo).inserted else { throw AppsError.duplicateGithubRepo(app.githubRepo) }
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
        }
    }

    /// `https://www.exalandru.com/…` without userinfo, port or whitespace.
    static func isValidWebsite(_ s: String) -> Bool {
        guard s.hasPrefix(websitePrefix), !s.contains(where: { $0.isWhitespace }),
              let c = URLComponents(string: s), c.scheme == "https", c.host == "www.exalandru.com",
              c.user == nil, c.password == nil, c.port == nil else { return false }
        return true
    }

    /// `[A-Za-z0-9._-]+`, not `.` or `..`, checked on bytes.
    static func isValidRepo(_ s: String) -> Bool {
        guard !s.isEmpty, s != ".", s != ".." else { return false }
        return s.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) || $0 == 0x2D || $0 == 0x2E || $0 == 0x5F }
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
