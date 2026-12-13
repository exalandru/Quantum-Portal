import XCTest
import QuantumStore
@testable import PortalCore

final class PrereleaseTests: XCTestCase {
    let owner = "exalandru", repo = "Quantum-Media-Encoder"

    // MARK: AppVersion

    func v(_ s: String) -> AppVersion { AppVersion(s)! }

    func testParsesFinalsAndRcs() {
        XCTAssertEqual(v("1.1.0").rc, nil)
        XCTAssertEqual(v("1.1.0-rc.1").rc, 1)
        XCTAssertEqual(v("1.1.0-rc.12").description, "1.1.0-rc.12")
        XCTAssertEqual(v("1.1.0-rc.1").label, "1.1.0 RC 1")
        XCTAssertEqual(v("1.1.0").label, "1.1.0")
        XCTAssertEqual(AppVersion.label("1.1.0-rc.2"), "1.1.0 RC 2")
        XCTAssertEqual(AppVersion.label("nightly"), "nightly")
    }

    func testMalformedVersionsDoNotParse() {
        for s in ["", "v1.1.0", "1.1.0-", "1.1.0-rc", "1.1.0-rc.", "1.1.0-rc.x", "1.1.0-rc.1.2", "1.1.0-beta.1", "1.1.0-RC.1",
                  "1.1.0+7", "-rc.1", "rc.1", "1..0-rc.1", "1.1.0-rc.-1", "1.1.0-rc.1-rc.2"] {
            XCTAssertNil(AppVersion(s), s)
        }
    }

    func testSemverOrdering() {
        XCTAssertLessThan(v("1.1.0-rc.1"), v("1.1.0-rc.2"))
        XCTAssertLessThan(v("1.1.0-rc.2"), v("1.1.0-rc.10"))      // numeric, not lexical
        XCTAssertLessThan(v("1.1.0-rc.10"), v("1.1.0"))
        XCTAssertLessThan(v("1.0.0"), v("1.1.0-rc.1"))
        XCTAssertLessThan(v("1.1.0-rc.9"), v("1.2.0-rc.1"))
        XCTAssertGreaterThan(v("1.1.0"), v("1.0.9"))
        XCTAssertEqual(v("1.1"), v("1.1.0"))
        XCTAssertEqual(v("1.1-rc.1"), v("1.1.0-rc.1"))
        XCTAssertFalse(v("1.1.0") < v("1.1.0"))
    }

    func testInstalledStringReadsQuantumPrereleaseKey() {
        func plist(_ pre: String?) -> NSDictionary {
            var d: [String: Any] = ["CFBundleShortVersionString": "1.1.0", "CFBundleVersion": "42"]
            if let pre { d["QuantumPrerelease"] = pre }
            return d as NSDictionary
        }
        XCTAssertEqual(AppVersion.installedString(plist: plist("rc.1")), "1.1.0-rc.1")
        XCTAssertEqual(AppVersion.installedString(plist: plist(nil)), "1.1.0")
        XCTAssertEqual(AppVersion.installedString(plist: plist("")), "1.1.0")
        XCTAssertEqual(AppVersion.installedString(plist: plist("  ")), "1.1.0")
        XCTAssertNil(AppVersion.installedString(plist: nil))
        XCTAssertEqual(AppVersion.prereleaseInfoKey, "QuantumPrerelease")
        // CFBundleVersion (the build integer) plays no part.
        XCTAssertEqual(AppVersion(AppVersion.installedString(plist: plist("rc.1"))!), v("1.1.0-rc.1"))
    }

    // MARK: release list parsing and channel selection

    func rel(_ tag: String, prerelease: Bool = false, draft: Bool = false, dmg: Bool = true, published: String = "2026-12-01T00:00:00Z") -> [String: Any] {
        var o: [String: Any] = ["tag_name": tag, "prerelease": prerelease, "draft": draft, "published_at": published, "body": "notes \(tag)"]
        o["assets"] = dmg ? [[
            "name": "Quantum-\(tag)-arm64.dmg", "size": 1000, "digest": "sha256:" + String(repeating: "a", count: 64),
            "browser_download_url": "https://github.com/\(owner)/\(repo)/releases/download/\(tag)/Quantum-\(tag)-arm64.dmg",
        ]] : [[String: Any]]()
        return o
    }

    func list(_ items: [[String: Any]]) -> Data { try! JSONSerialization.data(withJSONObject: items) }

    func pick(_ items: [[String: Any]], _ channel: ReleaseChannel) -> ReleaseLookup {
        ReleaseParser.select(list(items), owner: owner, repo: repo, channel: channel)
    }

    func testRcTagIsInstallableAndKeepsItsLabel() throws {
        let r = try XCTUnwrap(pick([rel("v1.1.0-rc.1", prerelease: true)], .includingPrereleases).release)
        XCTAssertEqual(r.version, "1.1.0-rc.1")
        XCTAssertEqual(r.tag, "v1.1.0-rc.1")
        XCTAssertTrue(r.isPrerelease)
        XCTAssertEqual(r.appVersion?.label, "1.1.0 RC 1")
    }

    func testOffIgnoresPrereleasesOnlyFinalsOffered() throws {
        let items = [rel("v1.1.0-rc.1", prerelease: true), rel("v1.0.0")]
        XCTAssertEqual(pick(items, .final).release?.version, "1.0.0")
        XCTAssertEqual(pick(items, .includingPrereleases).release?.version, "1.1.0-rc.1")
        XCTAssertEqual(pick([rel("v1.1.0-rc.1", prerelease: true)], .final), .noRelease)
        // An rc tag that GitHub did not flag, and a flagged tag without rc: both are test versions for OFF.
        XCTAssertEqual(pick([rel("v1.1.0-rc.1", prerelease: false)], .final), .noRelease)
        XCTAssertEqual(pick([rel("v1.1.0", prerelease: true)], .final), .noRelease)
    }

    func testHighestVersionWinsNotNewestDate() {
        let items = [rel("v1.1.0-rc.1", prerelease: true, published: "2026-12-09T00:00:00Z"),
                     rel("v1.1.0-rc.2", prerelease: true, published: "2026-12-05T00:00:00Z"),   // older date, higher rc
                     rel("v1.0.0", published: "2026-12-10T00:00:00Z")]
        XCTAssertEqual(pick(items, .includingPrereleases).release?.version, "1.1.0-rc.2")
        XCTAssertEqual(pick(items, .final).release?.version, "1.0.0")
    }

    func testFinalBeatsItsOwnRcs() {
        let items = [rel("v1.1.0-rc.2", prerelease: true), rel("v1.1.0"), rel("v1.1.0-rc.10", prerelease: true)]
        XCTAssertEqual(pick(items, .includingPrereleases).release?.version, "1.1.0")
    }

    func testDraftsAreIgnored() {
        let items = [rel("v1.2.0-rc.1", prerelease: true, draft: true), rel("v1.1.0", draft: true), rel("v1.0.0")]
        XCTAssertEqual(pick(items, .includingPrereleases).release?.version, "1.0.0")
        XCTAssertEqual(pick([rel("v1.0.0", draft: true)], .includingPrereleases), .noRelease)
        XCTAssertEqual(pick([], .includingPrereleases), .noRelease)
    }

    func testMalformedTagsAreSkippedOrReported() {
        let items = [rel("nightly"), rel("v1.1.0-beta.1", prerelease: true), rel("v1.0.0")]
        XCTAssertEqual(pick(items, .includingPrereleases).release?.version, "1.0.0")
        guard case .notInstallable = pick([rel("nightly")], .includingPrereleases) else { return XCTFail("expected notInstallable") }
        guard case .notInstallable = ReleaseParser.select(Data("{}".utf8), owner: owner, repo: repo, channel: .final) else { return XCTFail() }
        // The single-release parser also names the tag.
        let data = try! JSONSerialization.data(withJSONObject: rel("v1.1.0-beta.1", prerelease: true))
        guard case .notInstallable(let why) = ReleaseParser.parse(data, owner: owner, repo: repo, channel: .includingPrereleases) else { return XCTFail() }
        XCTAssertTrue(why.contains("v1.1.0-beta.1"))
    }

    func testMissingAssetsMakeTheNewestNotInstallable() {
        let items = [rel("v1.1.0-rc.1", prerelease: true, dmg: false), rel("v1.0.0")]
        guard case .notInstallable(let why) = pick(items, .includingPrereleases) else { return XCTFail("expected notInstallable") }
        XCTAssertTrue(why.contains("disk image"))
        XCTAssertEqual(pick(items, .final).release?.version, "1.0.0")    // OFF never sees the rc
    }

    func testSingleReleaseParserStillTreatsPrereleaseAsNoReleaseForFinalChannel() throws {
        let data = try JSONSerialization.data(withJSONObject: rel("v1.1.0-rc.1", prerelease: true))
        XCTAssertEqual(ReleaseParser.parse(data, owner: owner, repo: repo), .noRelease)
        XCTAssertEqual(ReleaseParser.parse(data, owner: owner, repo: repo, channel: .includingPrereleases).release?.version, "1.1.0-rc.1")
    }

    // MARK: Library: update offers

    func offer(installed: String?, release: String) -> String? {
        let app = AppEntry(appId: "a", bundleId: "com.exalandru.a", displayName: "A", summary: "", githubRepo: "Repo-a", requirements: [])
        let lookup = ReleaseLookup.release(AppRelease(version: release, tag: "v\(release)",
            dmgURL: URL(string: "https://github.com/exalandru/Repo-a/releases/download/v\(release)/a.dmg")!, dmgName: "a.dmg", size: 1,
            sha256: String(repeating: "b", count: 64)))
        let rows = Library.rows(apps: AppsCatalogue(sequence: 1, generatedAt: "t", apps: [app]), catalogue: nil,
                                installs: Installs(requirements: [], installed: []),
                                installedVersions: installed.map { ["com.exalandru.a": $0] } ?? [:], releases: ["a": lookup])
        return rows[0].updateAvailable
    }

    func testFinalUserIsOfferedRcWhenOnAndNothingWhenOff() {
        let items = [rel("v1.1.0-rc.1", prerelease: true), rel("v1.0.0")]
        let on = pick(items, .includingPrereleases).release!.version
        let off = pick(items, .final).release!.version
        XCTAssertEqual(offer(installed: "1.0.0", release: on), "1.1.0-rc.1")
        XCTAssertNil(offer(installed: "1.0.0", release: off))
    }

    func testRcUserWithOffIsOfferedTheFinalWhenItShipsNeverADowngrade() {
        // Installed 1.1.0-rc.2 (CFBundleShortVersionString 1.1.0 + QuantumPrerelease rc.2).
        XCTAssertNil(offer(installed: "1.1.0-rc.2", release: "1.0.0"))        // OFF, only the old final exists: no downgrade
        XCTAssertEqual(offer(installed: "1.1.0-rc.2", release: "1.1.0"), "1.1.0")  // the final ships: offered
        XCTAssertEqual(offer(installed: "1.1.0-rc.1", release: "1.1.0-rc.2"), "1.1.0-rc.2")
        XCTAssertNil(offer(installed: "1.1.0-rc.2", release: "1.1.0-rc.2"))
        XCTAssertNil(offer(installed: "1.1.0", release: "1.1.0-rc.3"))        // a final is never "updated" to its own rc
        XCTAssertNil(offer(installed: "1.1.0-rc.2", release: "1.1.0-rc.1"))
    }

    // MARK: client: channel, cache key and requests

    func testClientAsksTheListForTestVersionsAndLatestForFinalsOnly() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("portal-pre-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let fetcher = StubFetcher()
        let body = list([rel("v1.1.0-rc.1", prerelease: true), rel("v1.0.0")])
        fetcher.replies = [.init(status: 200, body: body), .init(status: 200, body: try JSONSerialization.data(withJSONObject: rel("v1.0.0")))]
        let client = ReleaseClient(owner: owner, fetcher: fetcher, cacheDir: dir, userAgent: "t")
        let on = await client.latest(repo: repo, force: true, channel: .includingPrereleases)
        XCTAssertEqual(on.release?.version, "1.1.0-rc.1")
        let off = await client.latest(repo: repo, force: false, channel: .final)    // a different cache key: not served from the ON answer
        XCTAssertEqual(off.release?.version, "1.0.0")
        XCTAssertEqual(fetcher.requests.map { $0.url!.path }, ["/repos/\(owner)/\(repo)/releases", "/repos/\(owner)/\(repo)/releases/latest"])
        // A repeat of ON is memoised.
        let again = await client.latest(repo: repo, force: false, channel: .includingPrereleases)
        XCTAssertEqual(again.release?.version, "1.1.0-rc.1")
        XCTAssertEqual(fetcher.requests.count, 2)
    }

    func testClientMapsListErrors() async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("portal-pre-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let fetcher = StubFetcher()
        fetcher.replies = [.init(status: 404, body: Data()), .init(status: 403, body: Data(), headers: ["X-RateLimit-Reset": "1800000000"]),
                           .init(status: 500, body: Data())]
        let client = ReleaseClient(owner: owner, fetcher: fetcher, cacheDir: dir, userAgent: "t")
        let a = await client.latest(repo: repo, force: true, channel: .includingPrereleases)
        XCTAssertEqual(a, .noRelease)
        let b = await client.latest(repo: repo, force: true, channel: .includingPrereleases)
        XCTAssertEqual(b, .rateLimited(resetAt: Date(timeIntervalSince1970: 1_800_000_000)))
        let c = await client.latest(repo: repo, force: true, channel: .includingPrereleases)
        XCTAssertEqual(c, .network("HTTP 500"))
    }

    // MARK: preferences and test seam

    func testTestVersionsFollowTheKindOfBuildAndPersist() {
        let name = "portal-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        addTeardownBlock { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        XCTAssertTrue(PortalPreferences(defaults: d, prereleaseBuild: true).testVersions)   // a release candidate offers them
        XCTAssertEqual(PortalPreferences(defaults: d, prereleaseBuild: true).channel, .includingPrereleases)
        let prefs = PortalPreferences(defaults: d, prereleaseBuild: false)
        XCTAssertFalse(prefs.testVersions)                      // a final: off
        XCTAssertEqual(prefs.channel, .final)
        prefs.testVersions = true
        XCTAssertTrue(PortalPreferences(defaults: d).testVersions)
        XCTAssertEqual(PortalPreferences(defaults: d).channel, .includingPrereleases)
        prefs.testVersions = false
        XCTAssertFalse(PortalPreferences(defaults: d, prereleaseBuild: true).testVersions)   // a stored choice wins
    }

    func testSeamParsesArgumentsAndFeedFetcherServesFiles() async throws {
        let seam = TestSeam(arguments: ["Portal", "--defaults-suite", "x.y", "--release-feed", "/tmp/feed", "--installed-versions", "/tmp/i.json"])
        XCTAssertEqual(seam.defaultsSuite, "x.y")
        XCTAssertEqual(seam.releaseFeed?.path, "/tmp/feed")
        XCTAssertEqual(seam.installedVersions?.path, "/tmp/i.json")
        let none = TestSeam(arguments: ["Portal", "--release-feed"])
        XCTAssertNil(none.releaseFeed); XCTAssertNil(none.defaultsSuite)
        XCTAssertTrue(seam.isolated); XCTAssertFalse(none.isolated)
        XCTAssertEqual(TestSeam.stateRestorationDefaults["ApplePersistenceIgnoreState"] as? Bool, true)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("portal-feed-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        try list([rel("v1.1.0-rc.1", prerelease: true)]).write(to: dir.appendingPathComponent("\(repo).releases.json"))
        let client = ReleaseClient(owner: owner, fetcher: FileFeedFetcher(directory: dir), cacheDir: dir.appendingPathComponent("cache"), userAgent: "t")
        let hit = await client.latest(repo: repo, force: true, channel: .includingPrereleases)
        XCTAssertEqual(hit.release?.version, "1.1.0-rc.1")
        let miss = await client.latest(repo: repo, force: true, channel: .final)     // no .latest.json: 404
        XCTAssertEqual(miss, .noRelease)

        let file = dir.appendingPathComponent("i.json")
        try Data(#"{"com.exalandru.qme":"1.0.0-rc.1"}"#.utf8).write(to: file)
        let located = try XCTUnwrap(FixtureAppLocator(file: file)).locate(bundleId: "com.exalandru.qme")
        XCTAssertEqual(located?.version, "1.0.0-rc.1")
        XCTAssertNil(FixtureAppLocator(file: file)?.locate(bundleId: "other"))
    }
}
