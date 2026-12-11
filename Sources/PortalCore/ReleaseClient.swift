import Foundation

/// The latest installable release of an app, read from its GitHub repository (spec §3.4).
public struct AppRelease: Sendable, Hashable {
    public var version: String        // tag without the leading "v"
    public var tag: String
    public var dmgURL: URL
    public var dmgName: String
    public var size: Int64
    public var sha256: String         // lowercase hex, from the GitHub asset digest
    public var notes: String?
    public var publishedAt: String?

    public init(version: String, tag: String, dmgURL: URL, dmgName: String, size: Int64, sha256: String,
                notes: String? = nil, publishedAt: String? = nil) {
        self.version = version; self.tag = tag; self.dmgURL = dmgURL; self.dmgName = dmgName
        self.size = size; self.sha256 = sha256; self.notes = notes; self.publishedAt = publishedAt
    }

    /// The parsed version; the parser only admits releases whose tag parses.
    public var appVersion: AppVersion? { AppVersion(version) }
    public var isPrerelease: Bool { appVersion?.isPrerelease ?? false }
}

/// What the Portal knows about the release of one app.
public enum ReleaseLookup: Sendable, Hashable {
    case release(AppRelease)
    /// 404, or only a draft / prerelease: the app has no release yet.
    case noRelease
    case notInstallable(String)
    case rateLimited(resetAt: Date?)
    case network(String)

    public var release: AppRelease? { if case .release(let r) = self { return r }; return nil }
}

/// One published release in an app's changelog (spec §3.4).
public struct ChangelogRelease: Sendable, Hashable, Identifiable {
    public var id: String { tag }
    public var tag: String
    public var version: String      // tag without the leading "v"
    public var title: String?       // GitHub release name when it differs from the tag
    public var body: String?
    public var publishedAt: String?
    public var isPrerelease: Bool

    public init(tag: String, version: String, title: String? = nil, body: String? = nil,
                publishedAt: String? = nil, isPrerelease: Bool = false) {
        self.tag = tag; self.version = version; self.title = title; self.body = body
        self.publishedAt = publishedAt; self.isPrerelease = isPrerelease
    }
}

public enum ChangelogLookup: Sendable, Hashable {
    /// Newest first; empty when the repository has no release.
    case releases([ChangelogRelease])
    case rateLimited(resetAt: Date?)
    case network(String)
}

/// One HTTP exchange; injected so tests need no network.
public protocol HTTPFetching: Sendable {
    func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionFetcher: HTTPFetching {
    public init() {}
    public func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

public enum ReleaseParser {
    /// Parses a `releases/latest` body. `repo` is the repository the answer must belong to.
    /// With the `.final` channel a draft or pre-release is "no release"; with `.includingPrereleases` an `-rc.N` is offered.
    public static func parse(_ data: Data, owner: String, repo: String, channel: ReleaseChannel = .final) -> ReleaseLookup {
        guard let any = try? JSONSerialization.jsonObject(with: data), let o = any as? [String: Any] else {
            return .notInstallable("unreadable release data")
        }
        return parseRelease(o, owner: owner, repo: repo, channel: channel)
    }

    /// Parses a `releases?per_page=100` body into the newest installable offer for `channel`:
    /// drafts are ignored, tags that are not versions cannot be ordered and are skipped, and with `.final`
    /// every pre-release (flagged by GitHub or tagged `-rc.N`) is skipped. Highest version wins, not newest date.
    public static func select(_ data: Data, owner: String, repo: String, channel: ReleaseChannel) -> ReleaseLookup {
        guard let any = try? JSONSerialization.jsonObject(with: data), let list = any as? [[String: Any]] else {
            return .notInstallable("unreadable release data")
        }
        var best: (version: AppVersion, object: [String: Any])?
        var skippedTags = 0
        for o in list {
            if (o["draft"] as? Bool) == true { continue }
            guard let tag = o["tag_name"] as? String else { continue }
            guard let v = AppVersion(tag.hasPrefix("v") ? String(tag.dropFirst()) : tag) else { skippedTags += 1; continue }
            if channel == .final, v.isPrerelease || (o["prerelease"] as? Bool) == true { continue }
            if best == nil || v > best!.version { best = (v, o) }
        }
        guard let best else { return skippedTags > 0 ? .notInstallable("no release tag is a version") : .noRelease }
        return parseRelease(best.object, owner: owner, repo: repo, channel: channel)
    }

    static func parseRelease(_ o: [String: Any], owner: String, repo: String, channel: ReleaseChannel) -> ReleaseLookup {
        if (o["draft"] as? Bool) == true { return .noRelease }
        guard let tag = o["tag_name"] as? String else { return .notInstallable("release has no tag") }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard let parsed = AppVersion(version) else { return .notInstallable("tag \(tag) is not a version") }
        if channel == .final, parsed.isPrerelease || (o["prerelease"] as? Bool) == true { return .noRelease }

        let assets = (o["assets"] as? [[String: Any]]) ?? []
        let dmgs = assets.filter { (($0["name"] as? String) ?? "").lowercased().hasSuffix(".dmg") }
        guard !dmgs.isEmpty else { return .notInstallable("no disk image in the release") }
        let asset = dmgs.first { (($0["name"] as? String) ?? "").lowercased().contains("arm64") } ?? dmgs[0]
        let name = (asset["name"] as? String) ?? ""
        guard let digest = asset["digest"] as? String, digest.hasPrefix("sha256:"),
              isSha256(String(digest.dropFirst(7))) else { return .notInstallable("the disk image has no sha256 digest") }
        guard let urlString = asset["browser_download_url"] as? String, isAllowed(urlString, owner: owner, repo: repo),
              let url = URL(string: urlString) else { return .notInstallable("the disk image is not hosted in \(owner)/\(repo)") }
        guard let size = (asset["size"] as? NSNumber)?.int64Value, size > 0 else { return .notInstallable("the disk image has no size") }
        let notes = (o["body"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return .release(AppRelease(version: version, tag: tag, dmgURL: url, dmgName: name, size: size,
                                   sha256: String(digest.dropFirst(7)), notes: notes, publishedAt: o["published_at"] as? String))
    }

    /// Parses a `releases?per_page=100` body: drafts skipped, newest first (by `published_at`, API order on ties).
    public static func parseAll(_ data: Data) -> [ChangelogRelease]? {
        guard let any = try? JSONSerialization.jsonObject(with: data), let list = any as? [[String: Any]] else { return nil }
        var out: [ChangelogRelease] = []
        for o in list {
            if (o["draft"] as? Bool) == true { continue }
            guard let tag = o["tag_name"] as? String, !tag.isEmpty else { continue }
            let name = (o["name"] as? String).flatMap { $0.isEmpty || $0 == tag ? nil : $0 }
            let body = (o["body"] as? String).flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            out.append(ChangelogRelease(tag: tag, version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag,
                                        title: name, body: body, publishedAt: o["published_at"] as? String,
                                        isPrerelease: (o["prerelease"] as? Bool) == true))
        }
        let indexed = out.enumerated().sorted { a, b in
            let da = a.element.publishedAt ?? "", db = b.element.publishedAt ?? ""
            return da != db ? da > db : a.offset < b.offset
        }
        return indexed.map(\.element)
    }

    static func isSha256(_ s: String) -> Bool {
        s.utf8.count == 64 && s.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }
    }

    /// `https://github.com/<owner>/<repo>/releases/download/<tag>/<file>`, nothing else (no userinfo, port, query, `..`).
    static func isAllowed(_ urlString: String, owner: String, repo: String) -> Bool {
        let prefix = "https://github.com/\(owner)/\(repo)/releases/download/"
        guard urlString.hasPrefix(prefix), urlString.count > prefix.count, let c = URLComponents(string: urlString),
              c.scheme == "https", c.host == "github.com", c.user == nil, c.password == nil, c.port == nil,
              c.query == nil, c.fragment == nil else { return false }
        let tail = urlString.dropFirst(prefix.count).split(separator: "/", omittingEmptySubsequences: false)
        return tail.count == 2 && tail.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }
}

/// Reads `releases/latest` of each app repository with a conditional cache (spec §3.4, D-b).
public actor ReleaseClient {
    public static let minimumInterval: TimeInterval = 600

    private let owner: String
    private let fetcher: any HTTPFetching
    private let cacheDir: URL
    private let userAgent: String
    private let now: @Sendable () -> Date
    private var memo: [String: (at: Date, result: ReleaseLookup)] = [:]   // key: repo, or repo + "+pre"

    public init(owner: String = AppsCatalogue.githubOwner, fetcher: any HTTPFetching = URLSessionFetcher(),
                cacheDir: URL = ReleaseClient.defaultCacheDir(), userAgent: String,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.owner = owner; self.fetcher = fetcher; self.cacheDir = cacheDir; self.userAgent = userAgent; self.now = now
    }

    /// `~/Library/Application Support/com.exalandru.portal/releases/`
    public static func defaultCacheDir() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("com.exalandru.portal/releases", isDirectory: true)
    }

    /// `force` is the explicit "Check for Updates"; otherwise a repo is asked at most once per 10 minutes.
    /// `channel` `.final` asks `releases/latest`; `.includingPrereleases` reads the release list and offers the highest version.
    public func latest(repo: String, force: Bool, channel: ReleaseChannel = .final) async -> ReleaseLookup {
        let key = channel == .final ? repo : repo + "+pre"
        if !force, let m = memo[key], now().timeIntervalSince(m.at) < Self.minimumInterval { return m.result }
        let result: ReleaseLookup
        switch channel {
        case .final: result = await query(repo: repo)
        case .includingPrereleases:
            switch await listBody(repo: repo) {
            case .body(let data): result = ReleaseParser.select(data, owner: owner, repo: repo, channel: channel)
            case .empty: result = .noRelease
            case .rateLimited(let reset): result = .rateLimited(resetAt: reset)
            case .failed(let message): result = .network(message)
            }
        }
        // A rate limit or network error is not remembered: the next launch or explicit check asks again.
        switch result {
        case .rateLimited, .network: break
        default: memo[key] = (now(), result)
        }
        return result
    }

    private func bodyURL(_ repo: String) -> URL { cacheDir.appendingPathComponent("\(repo).json") }
    private func etagURL(_ repo: String) -> URL { cacheDir.appendingPathComponent("\(repo).etag") }

    private func query(repo: String) async -> ReleaseLookup {
        guard AppsCatalogue.isValidRepo(repo), let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest") else {
            return .notInstallable("invalid repository name")
        }
        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("QuantumPortal/\(userAgent)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 20
        let cachedBody = try? Data(contentsOf: bodyURL(repo))
        if cachedBody != nil, let etag = try? String(contentsOf: etagURL(repo), encoding: .utf8), !etag.isEmpty {
            req.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let data: Data, http: HTTPURLResponse
        do { (data, http) = try await fetcher.fetch(req) } catch {
            if let cachedBody { return ReleaseParser.parse(cachedBody, owner: owner, repo: repo) }
            return .network((error as? URLError)?.localizedDescription ?? "\(error)")
        }
        switch http.statusCode {
        case 200:
            try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
            try? data.write(to: bodyURL(repo), options: .atomic)
            if let etag = http.value(forHTTPHeaderField: "ETag") {
                try? etag.write(to: etagURL(repo), atomically: true, encoding: .utf8)
            } else {
                try? FileManager.default.removeItem(at: etagURL(repo))
            }
            return ReleaseParser.parse(data, owner: owner, repo: repo)
        case 304:
            guard let cachedBody else { return .network("HTTP 304 without a cached answer") }
            return ReleaseParser.parse(cachedBody, owner: owner, repo: repo)
        case 404:
            try? FileManager.default.removeItem(at: bodyURL(repo))
            try? FileManager.default.removeItem(at: etagURL(repo))
            return .noRelease
        case 403, 429:
            let reset = http.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(TimeInterval.init).map { Date(timeIntervalSince1970: $0) }
            return .rateLimited(resetAt: reset)
        default:
            return .network("HTTP \(http.statusCode)")
        }
    }

    // MARK: full changelog

    private func allBodyURL(_ repo: String) -> URL { cacheDir.appendingPathComponent("\(repo).all.json") }
    private func allEtagURL(_ repo: String) -> URL { cacheDir.appendingPathComponent("\(repo).all.etag") }

    enum ListBody { case body(Data), empty, rateLimited(Date?), failed(String) }

    /// The raw `releases?per_page=100` answer (ETag cached; a failed request falls back to the cached body).
    func listBody(repo: String) async -> ListBody {
        guard AppsCatalogue.isValidRepo(repo),
              let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases?per_page=100") else {
            return .failed("invalid repository name")
        }
        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("QuantumPortal/\(userAgent)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 20
        let cachedBody = try? Data(contentsOf: allBodyURL(repo))
        if cachedBody != nil, let etag = try? String(contentsOf: allEtagURL(repo), encoding: .utf8), !etag.isEmpty {
            req.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let data: Data, http: HTTPURLResponse
        do { (data, http) = try await fetcher.fetch(req) } catch {
            if let cachedBody { return .body(cachedBody) }
            return .failed((error as? URLError)?.localizedDescription ?? "\(error)")
        }
        switch http.statusCode {
        case 200:
            guard ReleaseParser.parseAll(data) != nil else { return .failed("unreadable release data") }
            try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
            try? data.write(to: allBodyURL(repo), options: .atomic)
            if let etag = http.value(forHTTPHeaderField: "ETag") {
                try? etag.write(to: allEtagURL(repo), atomically: true, encoding: .utf8)
            } else {
                try? FileManager.default.removeItem(at: allEtagURL(repo))
            }
            return .body(data)
        case 304:
            guard let cachedBody else { return .failed("HTTP 304 without a cached answer") }
            return .body(cachedBody)
        case 404:
            try? FileManager.default.removeItem(at: allBodyURL(repo))
            try? FileManager.default.removeItem(at: allEtagURL(repo))
            return .empty
        case 403, 429:
            let reset = http.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(TimeInterval.init).map { Date(timeIntervalSince1970: $0) }
            return .rateLimited(reset)
        default:
            return .failed("HTTP \(http.statusCode)")
        }
    }

    /// Every published release of `repo`, newest first (the changelog sheet). Same headers, ETag cache and
    /// rate-limit handling as `latest`; a repository without releases (404) is an empty list.
    public func allReleases(repo: String) async -> ChangelogLookup {
        switch await listBody(repo: repo) {
        case .body(let data): return ReleaseParser.parseAll(data).map { .releases($0) } ?? .network("unreadable release data")
        case .empty: return .releases([])
        case .rateLimited(let reset): return .rateLimited(resetAt: reset)
        case .failed(let message): return .network(message)
        }
    }
}
