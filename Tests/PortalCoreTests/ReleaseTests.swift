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
}

final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var t = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.withLock { t } }
    func advance(_ s: TimeInterval) { lock.withLock { t = t.addingTimeInterval(s) } }
}
