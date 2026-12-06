import CryptoKit
import XCTest
@testable import PortalCore

final class StubFetcher: HTTPFetching, @unchecked Sendable {
    struct Reply { var status: Int; var body: Data; var headers: [String: String] = [:] }
    private let lock = NSLock()
    private(set) var requests: [URLRequest] = []
    var replies: [Reply] = []
    var error: Error?

    func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let reply: Reply = try lock.withLock {
            requests.append(request)
            if let error { throw error }
            return replies.isEmpty ? Reply(status: 500, body: Data()) : replies.removeFirst()
        }
        let r = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: "HTTP/2", headerFields: reply.headers)!
        return (reply.body, r)
    }
}

final class ReleaseTests: XCTestCase {
    static let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/qme-release-latest.json")
    let repo = "Quantum-Media-Encoder"

    func fixtureData() throws -> Data { try Data(contentsOf: Self.fixture) }

    /// The real payload with `mutate` applied to the top-level object.
    func payload(_ mutate: (inout [String: Any]) -> Void) throws -> Data {
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: fixtureData()) as? [String: Any])
        mutate(&o)
        return try JSONSerialization.data(withJSONObject: o)
    }

    func mutateAsset(_ f: @escaping (inout [String: Any]) -> Void) throws -> Data {
        try payload { o in
            var assets = o["assets"] as! [[String: Any]]
            f(&assets[0])
            o["assets"] = assets
        }
    }

    func parse(_ data: Data) -> ReleaseLookup { ReleaseParser.parse(data, owner: "exalandru", repo: repo) }

    func tempDir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("portal-rel-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: d) }
        return d
    }

    // MARK: parsing

    func testRealQMEPayloadParses() throws {
        guard case .release(let r) = parse(try fixtureData()) else { return XCTFail("not a release") }
        XCTAssertEqual(r.version, "1.0.0")
        XCTAssertEqual(r.tag, "v1.0.0")
        XCTAssertEqual(r.dmgName, "Quantum-Media-Encoder-1.0.0.dmg")
        XCTAssertEqual(r.dmgURL.absoluteString, "https://github.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/Quantum-Media-Encoder-1.0.0.dmg")
        XCTAssertEqual(r.size, 2_417_749)
        XCTAssertEqual(r.sha256, "04750e88707021c35f84f7a5a4d77978337dc19e05618462878ef5eab5bdd486")
        XCTAssertNotNil(r.publishedAt)
    }

    func testDraftAndPrereleaseAreIgnored() throws {
        XCTAssertEqual(parse(try payload { $0["draft"] = true }), .noRelease)
        XCTAssertEqual(parse(try payload { $0["prerelease"] = true }), .noRelease)
    }

    func testMissingDigestIsNotInstallable() throws {
        for digest in [NSNull(), "", "sha1:abcd", "sha256:XYZ", "sha256:" + String(repeating: "A", count: 64)] as [Any] {
            let data = try mutateAsset { $0["digest"] = digest }
            guard case .notInstallable = parse(data) else { return XCTFail("digest \(digest) accepted") }
        }
        guard case .notInstallable = parse(try mutateAsset { $0.removeValue(forKey: "digest") }) else { return XCTFail("absent digest accepted") }
    }

    func testForeignHostOrRepoPathIsNotInstallable() throws {
        let bad = [
            "https://evil.example.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/x.dmg",
            "https://github.com.evil.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/x.dmg",
            "https://github.com/exalandru/Other-Repo/releases/download/v1.0.0/x.dmg",
            "https://github.com/someone/Quantum-Media-Encoder/releases/download/v1.0.0/x.dmg",
            "http://github.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/x.dmg",
            "https://user@github.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/x.dmg",
            "https://github.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/../x.dmg",
            "https://github.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/x.dmg?x=1",
        ]
        for url in bad {
            guard case .notInstallable = parse(try mutateAsset { $0["browser_download_url"] = url }) else { return XCTFail("\(url) accepted") }
        }
    }

    func testNoDmgAndBadTag() throws {
        guard case .notInstallable = parse(try mutateAsset { $0["name"] = "x.zip" }) else { return XCTFail() }
        guard case .notInstallable = parse(try payload { $0["tag_name"] = "latest" }) else { return XCTFail() }
        guard case .notInstallable = parse(try payload { $0["tag_name"] = "v1.0-beta" }) else { return XCTFail() }
    }

    func testArm64AssetPreferred() throws {
        let data = try payload { o in
            var assets = o["assets"] as! [[String: Any]]
            var universal = assets[0]; universal["name"] = "App-universal.dmg"
            var arm = assets[0]; arm["name"] = "App-arm64.dmg"
            arm["browser_download_url"] = "https://github.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/App-arm64.dmg"
            universal["browser_download_url"] = "https://github.com/exalandru/Quantum-Media-Encoder/releases/download/v1.0.0/App-universal.dmg"
            assets = [universal, arm]
            o["assets"] = assets
        }
        XCTAssertEqual(parse(data).release?.dmgName, "App-arm64.dmg")
    }

    func testVersionOrderTenIsAboveNine() throws {
        XCTAssertTrue(DottedVersion("1.10.0")! > DottedVersion("1.9.0")!)
        let r = try XCTUnwrap(parse(try payload { $0["tag_name"] = "v1.10.0" }).release)
        XCTAssertEqual(r.version, "1.10.0")
        XCTAssertTrue(DottedVersion(r.version)! > DottedVersion("1.9.0")!)
    }

    // MARK: client

    func client(_ f: StubFetcher, dir: URL, now: @escaping @Sendable () -> Date = { Date() }) -> ReleaseClient {
        ReleaseClient(fetcher: f, cacheDir: dir, userAgent: "9.9.9", now: now)
    }

    func testRequestHeadersAndUnconditionalFirstFetch() async throws {
        let f = StubFetcher(); f.replies = [.init(status: 200, body: try fixtureData(), headers: ["ETag": "W/\"abc\""])]
        let c = client(f, dir: try tempDir())
        let r = await c.latest(repo: repo, force: true)
        XCTAssertNotNil(r.release)
        let req = f.requests[0]
        XCTAssertEqual(req.url?.absoluteString, "https://api.github.com/repos/exalandru/Quantum-Media-Encoder/releases/latest")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Accept"), "application/vnd.github+json")
        XCTAssertEqual(req.value(forHTTPHeaderField: "User-Agent"), "QuantumPortal/9.9.9")
        XCTAssertNil(req.value(forHTTPHeaderField: "If-None-Match"))
        XCTAssertNil(req.value(forHTTPHeaderField: "Authorization"))
    }

    func testNotModifiedUsesCache() async throws {
        let f = StubFetcher(); let dir = try tempDir()
        f.replies = [.init(status: 200, body: try fixtureData(), headers: ["ETag": "W/\"abc\""]), .init(status: 304, body: Data())]
        let c = client(f, dir: dir)
        let first = await c.latest(repo: repo, force: true)
        let second = await c.latest(repo: repo, force: true)
        XCTAssertEqual(first, second)
        XCTAssertNotNil(second.release)
        XCTAssertEqual(f.requests[1].value(forHTTPHeaderField: "If-None-Match"), "W/\"abc\"")
        // A new client (next launch) reads the cache from disk the same way.
        f.replies = [.init(status: 304, body: Data())]
        let again = await client(f, dir: dir).latest(repo: repo, force: false)
        XCTAssertEqual(again, first)
        XCTAssertEqual(f.requests[2].value(forHTTPHeaderField: "If-None-Match"), "W/\"abc\"")
    }

    func testAtMostOnceEveryTenMinutesExceptExplicitCheck() async throws {
        let f = StubFetcher(); let clock = Clock()
        f.replies = [.init(status: 200, body: try fixtureData()), .init(status: 200, body: try fixtureData()), .init(status: 200, body: try fixtureData())]
        let c = client(f, dir: try tempDir(), now: { clock.now })
        _ = await c.latest(repo: repo, force: false)
        clock.advance(599)
        _ = await c.latest(repo: repo, force: false)
        XCTAssertEqual(f.requests.count, 1)
        _ = await c.latest(repo: repo, force: true)
        XCTAssertEqual(f.requests.count, 2)
        clock.advance(601)
        _ = await c.latest(repo: repo, force: false)
        XCTAssertEqual(f.requests.count, 3)
    }

    func testRateLimitedWithResetTime() async throws {
        let f = StubFetcher()
        f.replies = [.init(status: 403, body: Data(), headers: ["X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "1796201345"])]
        let r = await client(f, dir: try tempDir()).latest(repo: repo, force: true)
        XCTAssertEqual(r, .rateLimited(resetAt: Date(timeIntervalSince1970: 1_796_201_345)))
        f.replies = [.init(status: 429, body: Data())]
        let r2 = await client(f, dir: try tempDir()).latest(repo: repo, force: true)
        XCTAssertEqual(r2, .rateLimited(resetAt: nil))
    }

    func testNotFoundMeansNoReleaseAndDropsCache() async throws {
        let f = StubFetcher(); let dir = try tempDir()
        f.replies = [.init(status: 200, body: try fixtureData(), headers: ["ETag": "x"]), .init(status: 404, body: Data("{}".utf8))]
        let c = client(f, dir: dir)
        _ = await c.latest(repo: repo, force: true)
        let r = await c.latest(repo: repo, force: true)
        XCTAssertEqual(r, .noRelease)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("\(repo).json").path))
    }

    func testNetworkErrorFallsBackToCacheElseReportsNetwork() async throws {
        let f = StubFetcher(); let dir = try tempDir()
        f.error = URLError(.notConnectedToInternet)
        let none = await client(f, dir: dir).latest(repo: repo, force: true)
        guard case .network = none else { return XCTFail("\(none)") }
        f.error = nil
        f.replies = [.init(status: 200, body: try fixtureData(), headers: ["ETag": "x"])]
        _ = await client(f, dir: dir).latest(repo: repo, force: true)
        f.error = URLError(.notConnectedToInternet)
        let cached = await client(f, dir: dir).latest(repo: repo, force: true)
        XCTAssertNotNil(cached.release)
    }

    func testServerErrorIsNetwork() async throws {
        let f = StubFetcher(); f.replies = [.init(status: 502, body: Data())]
        let r = await client(f, dir: try tempDir()).latest(repo: repo, force: true)
        XCTAssertEqual(r, .network("HTTP 502"))
    }

    // MARK: full changelog (D-d)

    static let qmcAll = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/qmc-releases.json")

    /// The real QMC list plus synthetic siblings: a draft, a pre-release, an older and a newer release (API order scrambled).
    func listPayload() throws -> Data {
        let real = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: Self.qmcAll)) as? [[String: Any]])
        func make(_ tag: String, _ date: String, draft: Bool = false, pre: Bool = false, body: String = "notes") -> [String: Any] {
            ["tag_name": tag, "name": tag, "draft": draft, "prerelease": pre, "published_at": date, "body": body, "assets": []]
        }
        let list = [make("v0.9.0", "2026-11-01T10:00:00Z")] + real
            + [make("v1.1.0-beta.1", "2026-12-04T10:00:00Z", pre: true), make("v1.2.0", "2026-12-05T10:00:00Z", draft: true),
               make("v1.0.1", "2026-12-03T10:00:00Z")]
        return try JSONSerialization.data(withJSONObject: list)
    }

    func testAllReleasesParsing() throws {
        let list = try XCTUnwrap(ReleaseParser.parseAll(listPayload()))
        XCTAssertEqual(list.map(\.tag), ["v1.1.0-beta.1", "v1.0.1", "v1.0.0", "v0.9.0"])   // draft skipped, newest first
        XCTAssertEqual(list.map(\.isPrerelease), [true, false, false, false])
        XCTAssertEqual(list[2].version, "1.0.0")
        XCTAssertTrue(try XCTUnwrap(list[2].body).contains("## Models"))
        XCTAssertNil(ReleaseParser.parseAll(Data("{}".utf8)))
    }

    func testRealQMCListHasOneReleaseWithBody() throws {
        let list = try XCTUnwrap(ReleaseParser.parseAll(Data(contentsOf: Self.qmcAll)))
        XCTAssertEqual(list.map(\.tag), ["v1.0.0"])
        XCTAssertNotNil(list[0].publishedAt)
    }

    func testAllReleasesRequestAndCache304() async throws {
        let dir = try tempDir()
        let f = StubFetcher(); f.replies = [.init(status: 200, body: try listPayload(), headers: ["ETag": "W/\"l1\""])]
        let c = client(f, dir: dir)
        guard case .releases(let first) = await c.allReleases(repo: repo) else { return XCTFail() }
        XCTAssertEqual(first.count, 4)
        let req = f.requests[0]
        XCTAssertEqual(req.url?.absoluteString, "https://api.github.com/repos/exalandru/Quantum-Media-Encoder/releases?per_page=100")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Accept"), "application/vnd.github+json")
        XCTAssertEqual(req.value(forHTTPHeaderField: "User-Agent"), "QuantumPortal/9.9.9")
        XCTAssertNil(req.value(forHTTPHeaderField: "If-None-Match"))
        // 304 from a new client: answered from the cache file, conditional request sent.
        let f2 = StubFetcher(); f2.replies = [.init(status: 304, body: Data())]
        guard case .releases(let again) = await client(f2, dir: dir).allReleases(repo: repo) else { return XCTFail() }
        XCTAssertEqual(again, first)
        XCTAssertEqual(f2.requests[0].value(forHTTPHeaderField: "If-None-Match"), "W/\"l1\"")
        // the latest-release cache of the same repo is a different file
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("\(repo).json").path))
    }

    func testAllReleasesErrors() async throws {
        let dir = try tempDir()
        let f = StubFetcher(); f.replies = [.init(status: 404, body: Data())]
        let r1 = await client(f, dir: dir).allReleases(repo: repo)
        XCTAssertEqual(r1, .releases([]))
        f.replies = [.init(status: 403, body: Data(), headers: ["X-RateLimit-Reset": "1800000000"])]
        let r2 = await client(f, dir: dir).allReleases(repo: repo)
        XCTAssertEqual(r2, .rateLimited(resetAt: Date(timeIntervalSince1970: 1_800_000_000)))
        f.replies = [.init(status: 500, body: Data())]
        let r3 = await client(f, dir: dir).allReleases(repo: repo)
        XCTAssertEqual(r3, .network("HTTP 500"))
        let r4 = await client(f, dir: dir).allReleases(repo: "../x")
        XCTAssertEqual(r4, .network("invalid repository name"))
        // network failure falls back to the cache
        f.replies = [.init(status: 200, body: try listPayload())]
        _ = await client(f, dir: dir).allReleases(repo: repo)
        let down = StubFetcher(); down.error = URLError(.notConnectedToInternet)
        guard case .releases(let cached) = await client(down, dir: dir).allReleases(repo: repo) else { return XCTFail() }
        XCTAssertEqual(cached.count, 4)
    }
}

final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var t = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.withLock { t } }
    func advance(_ s: TimeInterval) { lock.withLock { t = t.addingTimeInterval(s) } }
}
