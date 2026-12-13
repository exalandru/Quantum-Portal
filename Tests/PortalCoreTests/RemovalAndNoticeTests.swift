import XCTest
import QuantumStore
import QuantumUpdates
@testable import PortalCore

// rc.3 lot P: who needs a model (P3), models the catalogue no longer offers (P4), error texts (P5/P-A5), Move Store wording
// (P-A10) and Portal's own update notice (P-A7).

private let qis = "com.exalandru.qis", qmc = "com.exalandru.qmc", ghost = "com.example.unknown"
private let names = [qis: "Quantum Image Studio", qmc: "Quantum Music Composer"]

private func req(_ app: String, _ model: String = "m", _ v: Variant = .q8) -> InstallRequirement {
    InstallRequirement(app: app, modelId: model, variant: v, minRelease: 1)
}

final class ModelUsageTests: XCTestCase {
    func use(_ reqs: [InstallRequirement], installedApps: Set<String>, variants: [Variant] = [.q8],
             rules: RequirementRules = RequirementRules(apps: nil)) -> ModelUse {
        ModelUsage.use(modelId: "m", installedVariants: variants, requirements: reqs, installedBundleIds: installedApps, names: names, rules: rules)
    }

    // The lock is the app's own word: its installed bundle's list, then apps.json, and with neither the model is required.
    func testOnlyAModelAnInstalledAppCannotWorkWithoutIsLocked() {
        var rules = RequirementRules(own: [qis: ["m": true, "base": false]], apps: nil)
        rules.listed = [qis: ["m": false], qmc: ["m": true, "base": false]]
        XCTAssertFalse(rules.isRequired(app: qis, modelId: "m"), "the installed bundle says optional; apps.json is not asked")
        XCTAssertTrue(rules.isRequired(app: qis, modelId: "base"))
        XCTAssertFalse(rules.isRequired(app: qis, modelId: "dropped"), "the installed app no longer lists it")
        XCTAssertFalse(rules.isRequired(app: qmc, modelId: "m"), "no bundle list: apps.json")
        XCTAssertTrue(rules.isRequired(app: qmc, modelId: "base"))
        XCTAssertTrue(rules.isRequired(app: qmc, modelId: "unlisted"), "nobody says: required")
        XCTAssertTrue(rules.isRequired(app: ghost, modelId: "m"), "an unknown app is never broken by a guess")

        let optional = use([req(qis), req(qmc)], installedApps: [qis, qmc], rules: rules)
        XCTAssertEqual(optional.neededBy, ["Quantum Image Studio", "Quantum Music Composer"])
        XCTAssertEqual(optional.requiredBy, [])
        XCTAssertFalse(optional.locked, "used by two installed apps, optional for both: removable")
        let mixed = use([req(qis), req(ghost)], installedApps: [qis, ghost], rules: rules)
        XCTAssertEqual(mixed.requiredBy, [ghost])
        XCTAssertTrue(mixed.locked)
    }

    func testAnAppsOwnRequirementsFileIsRead() throws {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent("rules-\(UUID().uuidString).app")
        let res = app.appendingPathComponent("Contents/Resources")
        try FileManager.default.createDirectory(at: res, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: app) }
        XCTAssertNil(RequirementRules.read(appURL: app), "no file: the caller falls back to apps.json")
        try Data(#"{"schema":"quantum-requirements/1","models":[{"modelId":"a","optional":true},{"modelId":"b","optional":false},{"modelId":"c"},{"future":1}]}"#.utf8)
            .write(to: res.appendingPathComponent("quantum-requirements.json"))
        XCTAssertEqual(RequirementRules.read(appURL: app), ["a": true, "b": false, "c": false])
        try Data("{".utf8).write(to: res.appendingPathComponent("quantum-requirements.json"))
        XCTAssertNil(RequirementRules.read(appURL: app))
    }

    func testRequiredByTwoAppsOneUninstalled() {
        let u = use([req(qis), req(qmc)], installedApps: [qis])
        XCTAssertEqual(u.neededBy, ["Quantum Image Studio"])
        XCTAssertTrue(u.locked)
        XCTAssertEqual(u.stale, [req(qmc)])
        XCTAssertEqual(Set(u.requirements), [req(qis), req(qmc)])
    }

    func testRequiredByAppUnknownToAppsJsonShowsItsBundleId() {
        let u = use([req(ghost)], installedApps: [ghost])
        XCTAssertEqual(u.neededBy, [ghost])
        XCTAssertTrue(u.locked)
    }

    func testRequirementOfUninstalledAppDoesNotLock() {
        let u = use([req(ghost), req(qmc)], installedApps: [])
        XCTAssertFalse(u.locked)
        XCTAssertEqual(u.neededBy, [])
        XCTAssertEqual(u.stale.count, 2)
    }

    func testNoRequirementAtAll() {
        let u = use([], installedApps: [qis, qmc])
        XCTAssertEqual(u, ModelUse(neededBy: [], requirements: [], stale: []))
        XCTAssertFalse(u.locked)
    }

    func testRequirementForAnotherVariantIsIgnored() {
        let u = use([req(qis, "m", .q4), req(qis, "other", .q8)], installedApps: [qis], variants: [.q8])
        XCTAssertFalse(u.locked)
        XCTAssertTrue(u.requirements.isEmpty)
        XCTAssertTrue(use([req(qis, "m", .q4)], installedApps: [qis], variants: [.q4]).locked)
    }

    func testNamesAreSortedAndDeduplicated() {
        let u = use([req(qmc), req(qis), req(qis, "m", .q8)], installedApps: [qis, qmc])
        XCTAssertEqual(u.neededBy, ["Quantum Image Studio", "Quantum Music Composer"])
    }

    func testPortalItselfIsNeverInstalledForTheLock() {
        let set = ModelUsage.installedBundleIds(candidates: [qis, "com.exalandru.portal", qmc], ownBundleId: "com.exalandru.portal",
                                                isInstalled: { $0 != qmc })
        XCTAssertEqual(set, [qis])
    }

    // The card: lock, tooltip and 'why' line come from the store's records; the tooltip no longer promises a cleanup.
    func testCardLockTooltipAndWhyLine() throws {
        let entry = CatalogueEntry(modelId: "m", displayName: "M", origin: .published, license: CatalogueLicense(id: "l", acceptance: .none),
                                   release: 1, variants: ["q8": CatalogueVariant(totalBytes: 10)])
        let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [])   // apps.json lists nothing: names fall back to ids / empty map
        let installs = Installs(requirements: [req(qis), req(qmc)],
                                installed: [InstalledModel(modelId: "m", variant: .q8, release: 1, manifestSha256: "x", origin: .published, installedAt: "t")])
        let have = [InstalledBlobs(modelId: "m", variant: .q8, release: 1, blobs: ["b": 10])]
        let locked = try XCTUnwrap(ModelsLibrary.cards(catalogue: Catalogue(sequence: 1, generatedAt: "t", models: [entry]), apps: apps,
                                                       installs: installs, installed: have, installedBundleIds: [qis]).first)
        XCTAssertFalse(locked.isRemovable)
        XCTAssertEqual(locked.neededBy, [qis])   // not in apps.json: shown as the bundle id
        XCTAssertEqual(locked.removeHelp, "Needed by \(qis) \u{00B7} it stays while the app is installed")
        XCTAssertFalse(locked.removeHelp.contains("removed with the app"))
        XCTAssertEqual(locked.whyLine, locked.removeHelp)
        let free = try XCTUnwrap(ModelsLibrary.cards(catalogue: Catalogue(sequence: 1, generatedAt: "t", models: [entry]), apps: apps,
                                                     installs: installs, installed: have, installedBundleIds: []).first)
        XCTAssertTrue(free.isRemovable)
        XCTAssertEqual(free.removeHelp, "Remove\u{2026}")
        XCTAssertEqual(free.whyLine, "No installed app needs it.")
        // Optional for the installed app: removable, and the card says who uses it.
        let used = try XCTUnwrap(ModelsLibrary.cards(catalogue: Catalogue(sequence: 1, generatedAt: "t", models: [entry]), apps: apps,
                                                     installs: installs, installed: have, installedBundleIds: [qis],
                                                     rules: RequirementRules(own: [qis: ["m": true]], apps: apps)).first)
        XCTAssertTrue(used.isRemovable)
        XCTAssertEqual(used.neededBy, [qis])
        XCTAssertEqual(used.removeHelp, "Remove\u{2026}")
        XCTAssertEqual(used.whyLine, "Used by \(qis) \u{00B7} optional")
    }

    // The removal plan: stale records leave with the model; a locked model has the installed holders in `appNames`.
    func testRemovalPlanCarriesStaleRecordsAndNames() throws {
        let installs = Installs(requirements: [req(qmc), req(qis, "m", .q4)],
                                installed: [InstalledModel(modelId: "m", variant: .q8, release: 1, manifestSha256: "x", origin: .published, installedAt: "t")])
        let have = [InstalledBlobs(modelId: "m", variant: .q8, release: 1, blobs: ["b": 10])]
        let plan = try XCTUnwrap(RemovalPlan.make(modelId: "m", installs: installs, installed: have, installedBundleIds: [qis], names: names))
        XCTAssertEqual(plan.requirements, [req(qmc)], "the uninstalled app's record goes, the other variant's record stays")
        XCTAssertTrue(plan.appNames.isEmpty, "nothing installed needs it")
        XCTAssertEqual(plan.bytesFreed, 10)
    }

    func testRemovalPlanForModelWithUnreadableManifestStillExists() throws {
        let installs = Installs(requirements: [req(qmc)],
                                installed: [InstalledModel(modelId: "m", variant: .q8, release: 1, manifestSha256: "x", origin: .published, installedAt: "t")])
        let plan = try XCTUnwrap(RemovalPlan.make(modelId: "m", installs: installs, installed: [], installedBundleIds: [], names: names))
        XCTAssertEqual(plan.variants, [.q8])
        XCTAssertEqual(plan.requirements, [req(qmc)])
        XCTAssertNil(RemovalPlan.make(modelId: "gone", installs: installs, installed: [], installedBundleIds: [], names: names))
    }
}

final class RetiredModelTests: XCTestCase {
    func entry(_ id: String) -> CatalogueEntry {
        CatalogueEntry(modelId: id, displayName: id.uppercased(), origin: .published, license: CatalogueLicense(id: "l", acceptance: .none),
                       release: 1, kind: "video", variants: ["q8": CatalogueVariant(totalBytes: 10)])
    }
    func installed(_ id: String, _ v: Variant = .q8, origin: Origin = .published) -> InstalledModel {
        InstalledModel(modelId: id, variant: v, release: 1, manifestSha256: "x", origin: origin, installedAt: "t")
    }
    let apps = AppsCatalogue(sequence: 1, generatedAt: "t", apps: [])

    func cards(catalogue: Catalogue?, installs: Installs, blobs: [InstalledBlobs], bundles: Set<String> = [], filter: ModelFilter = .all) -> [ModelCard] {
        ModelsLibrary.cards(catalogue: catalogue, apps: apps, installs: installs, installed: blobs, installedBundleIds: bundles, filter: filter)
    }

    func testInstalledModelOutsideTheCatalogueIsListedWithSizeAndLock() throws {
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [entry("kept")])
        let installs = Installs(requirements: [req(qis, "old")], installed: [installed("kept"), installed("old"), installed("minimax-h3-image", origin: .localConversion)])
        let blobs = [InstalledBlobs(modelId: "old", variant: .q8, release: 1, blobs: ["a": 40, "b": 2]),
                     InstalledBlobs(modelId: "kept", variant: .q8, release: 1, blobs: ["k": 5])]
        let all = cards(catalogue: cat, installs: installs, blobs: blobs, bundles: [qis])
        XCTAssertEqual(all.map(\.modelId).sorted(), ["kept", "minimax-h3-image", "old"])
        let old = try XCTUnwrap(all.first { $0.modelId == "old" })
        XCTAssertTrue(old.retired)
        XCTAssertEqual(old.section, .other)
        XCTAssertEqual(old.installedBytes, 42)
        XCTAssertEqual(old.installedVariant, .q8)
        XCTAssertFalse(old.isRemovable)
        XCTAssertEqual(old.whyLine, "No longer in the catalogue. Needed by \(qis) \u{00B7} it stays while the app is installed")
        let conv = try XCTUnwrap(all.first { $0.modelId == "minimax-h3-image" })
        XCTAssertEqual(conv.entry.displayName, "MiniMax H3-Image")
        XCTAssertEqual(conv.entry.origin, .localConversion, "a locally converted model keeps its label")
        XCTAssertTrue(conv.isRemovable)
        XCTAssertEqual(conv.whyLine, "No installed app needs it.", "a local conversion was never in the catalogue")
        XCTAssertFalse(all.first { $0.modelId == "kept" }!.retired)
    }

    func testNoCatalogueNoRetiredCards() {
        let installs = Installs(requirements: [], installed: [installed("old")])
        XCTAssertTrue(cards(catalogue: nil, installs: installs, blobs: []).isEmpty)
    }

    func testRetiredSectionCountsStayHonest() {
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [entry("kept")])
        let installs = Installs(requirements: [], installed: [installed("old")])
        let blobs = [InstalledBlobs(modelId: "old", variant: .q8, release: 1, blobs: ["a": 4])]
        let all = cards(catalogue: cat, installs: installs, blobs: blobs)
        let other = ModelsLibrary.groups(visible: all, all: all).first { $0.section == .other }
        XCTAssertEqual(other?.installedCount, 1)
        XCTAssertEqual(other?.catalogueCount, 0, "a model the catalogue does not offer is not counted as in the catalogue")
        XCTAssertEqual(cards(catalogue: cat, installs: installs, blobs: blobs, filter: .available).map(\.modelId), ["kept"])
    }

    func testSecondInstalledVariantIsOneCard() {
        let cat = Catalogue(sequence: 1, generatedAt: "t", models: [])
        let installs = Installs(requirements: [], installed: [installed("old", .q8), installed("old", .q4)])
        let all = cards(catalogue: cat, installs: installs, blobs: [])
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].installedVariants, [.q8, .q4])
        XCTAssertNil(all[0].installedBytes, "no readable manifest: no size shown")
    }
}

final class UserMessageTests: XCTestCase {
    // Every StoreError case; the Kit adds none without this list being extended (the switch below is exhaustive).
    static let storeErrors: [StoreError] = [
        .integrity("$QUANTUM_DEV_DATA/QuantumStore-blobs/tmp/ab12.part"), .io(errno: 28, path: "$QUANTUM_DEV_DATA/QuantumStore-blobs/tmp/x.part"),
        .corrupt(path: "/x/installs.json"), .invalidDigest(String(repeating: "a", count: 64)), .notInstallable(.localConversion),
        .licenseDeclined, .http(404), .http(401), .http(403), .http(429), .http(503), .http(418), .noManifest(.q4),
        .manifestMismatch("sha256 \(String(repeating: "b", count: 64))"), .notCanonical,
        .releaseConflict(modelId: "m", variant: .q8, release: 2), .notRequired(app: qis, modelId: "m", variant: .q8),
        .notInstalled(modelId: "m", variant: .q8, minRelease: 1), .unknownPath("a/b"), .missingDependency("m"),
        .unreadableLease(path: "/x/leases/1.json"), .storeOffline(volume: "Archive"), .storeOffline(volume: "unknown"), .busy,
        .catalogueRollback(have: 5, got: 4), .catalogueConflict, .noAppGroup("group.x"), .downloadInProgress(bundleId: qmc),
        .updateRequired(.schema("quantum-catalog/2")), .updateRequired(.storeClient(9)), .updateRequired(.minClient(9)),
        .notEnoughSpace(needed: 12_000_000_000, free: 3_000_000, volume: "Archive"), .notEnoughSpace(needed: nil, free: nil, volume: nil),
    ]

    static func isExhaustive(_ e: StoreError) -> Bool {   // compile-time list of cases: a new Kit case breaks the build here
        switch e {
        case .integrity, .io, .corrupt, .invalidDigest, .notInstallable, .licenseDeclined, .http, .noManifest, .manifestMismatch,
             .notCanonical, .releaseConflict, .notRequired, .notInstalled, .unknownPath, .missingDependency, .unreadableLease,
             .storeOffline, .busy, .catalogueRollback, .catalogueConflict, .noAppGroup, .downloadInProgress, .updateRequired,
             .notEnoughSpace: return true
        }
    }

    func assertPlain(_ text: String, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(text.isEmpty, what, file: file, line: line)
        XCTAssertFalse(text.contains("("), "\(what): \(text)", file: file, line: line)
        XCTAssertFalse(text.lowercased().contains("errno"), "\(what): \(text)", file: file, line: line)
        XCTAssertNil(text.range(of: "[0-9a-f]{64}", options: .regularExpression), "\(what): \(text)", file: file, line: line)
        XCTAssertFalse(text.contains("/Volumes"), "\(what): \(text)", file: file, line: line)
    }

    func testEveryStoreErrorShowsAPlainSentence() {
        XCTAssertTrue(Self.storeErrors.allSatisfy(Self.isExhaustive))
        for e in Self.storeErrors { assertPlain(UserMessage.text(e), "\(e)") }
    }

    func testFormatErrorsAndOthers() {
        for e: FormatError in [.malformed("x"), .invalidSequence(0), .invalidModelId("Bad Id"), .duplicateModelId("m")] {
            assertPlain(UserMessage.text(e), "\(e)")
        }
        XCTAssertEqual(UserMessage.text(URLError(.notConnectedToInternet)), URLError(.notConnectedToInternet).localizedDescription)
    }

    func testNonLocalizedErrorGetsTheFallback() {
        struct Plain: Error { let secret = "errno 28 /x" }
        XCTAssertEqual(UserMessage.text(Plain()), "Something went wrong. Try again.")
        XCTAssertEqual(UserMessage.text(CancellationError()), "Something went wrong. Try again.")
    }
}

final class MoveWordingTests: XCTestCase {
    func testConfirmationSaysOthersWaitAndUnfinishedDownloadsRestart() {
        XCTAssertEqual(MoveStoreCheck.confirmationNotes, ["Other Quantum apps wait until the move is finished.",
                                                          "Downloads that are not finished start again after the move."])
    }
}

// MARK: Portal's own update

final class RecordingHTTP: UpdateHTTP, @unchecked Sendable {
    private let lock = NSLock()
    private var _urls: [URL] = []
    let body: String
    init(tags: [String]) {
        body = "[" + tags.map { tag in
            #"{"tag_name":"\#(tag)","draft":false,"prerelease":\#(tag.contains("-")),"assets":[{"name":"Quantum-Portal.dmg"}]}"#
        }.joined(separator: ",") + "]"
    }
    var urls: [URL] { lock.withLock { _urls } }
    func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { _urls.append(request.url!) }
        return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}

/// Fails every request that reaches the real URL loading system and records it; each test asserts none arrived.
final class NoRealRequestProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var count = 0
    private static let lock = NSLock()
    override class func canInit(with request: URLRequest) -> Bool { lock.withLock { count += 1 }; return true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

@MainActor
final class PortalSelfUpdateTests: XCTestCase {
    override func setUp() { NoRealRequestProtocol.count = 0; URLProtocol.registerClass(NoRealRequestProtocol.self) }
    override func tearDown() {
        URLProtocol.unregisterClass(NoRealRequestProtocol.self)
        XCTAssertEqual(NoRealRequestProtocol.count, 0, "a test reached the real network")
    }

    func notifier(tags: [String], running: String = "1.0.0", testVersions: Bool) async -> (UpdateNotifier, RecordingHTTP, MemoryUpdateState) {
        let http = RecordingHTTP(tags: tags), state = MemoryUpdateState()
        let checker = UpdateChecker(app: PortalSelfUpdate.app, running: SemanticVersion(running)!, store: state, http: http)
        _ = await checker.check()   // fills the remembered tags through the fake: no sleeping, no race
        let n = PortalSelfUpdate.notifier(running: SemanticVersion(running)!, state: state, http: http, testVersions: testVersions)
        n.start()
        return (n, http, state)
    }

    func testNewerFinalReleaseIsAnnouncedAndOnlyOneRequestMade() async throws {
        let (n, http, _) = await notifier(tags: ["v1.0.1", "v1.0.0"], testVersions: false)
        let update = try XCTUnwrap(n.available)
        XCTAssertEqual(update.tag, "v1.0.1")
        XCTAssertEqual(PortalSelfUpdate.noticeText(update), "Quantum Portal 1.0.1 is available")
        XCTAssertEqual(PortalSelfUpdate.releasePage(for: update).absoluteString, "https://github.com/exalandru/Quantum-Portal/releases/tag/v1.0.1")
        XCTAssertEqual(http.urls.map(\.absoluteString), ["https://api.github.com/repos/exalandru/Quantum-Portal/releases?per_page=30"])
    }

    func testNoNewerReleaseNoNotice() async {
        let (n, _, _) = await notifier(tags: ["v1.0.0"], testVersions: false)
        XCTAssertNil(n.available)
    }

    func testTestVersionsPreferenceDecidesWhetherARcIsOffered() async throws {
        let (n, _, _) = await notifier(tags: ["v1.1.0-rc.1", "v1.0.1"], testVersions: false)
        XCTAssertEqual(n.available?.tag, "v1.0.1", "off: finals only")
        n.testVersions = true
        XCTAssertEqual(n.available?.tag, "v1.1.0-rc.1")
        XCTAssertEqual(PortalSelfUpdate.noticeText(try XCTUnwrap(n.available)), "Quantum Portal 1.1.0 RC 1 is available")
        n.testVersions = false
        XCTAssertEqual(n.available?.tag, "v1.0.1")
    }

    func testNoticeOpensTheReleasePageNeverPortal() async {
        let (n, _, _) = await notifier(tags: ["v1.0.1"], testVersions: false)
        XCTAssertEqual(n.destination, .downloadPage(PortalSelfUpdate.app.downloadPage))
        XCTAssertEqual(PortalSelfUpdate.app.repo, "Quantum-Portal")
        XCTAssertEqual(PortalSelfUpdate.app.downloadPage.host, "github.com")
    }

    func testDismissHidesThatReleaseOnly() async {
        let (n, _, _) = await notifier(tags: ["v1.0.1"], testVersions: false)
        n.dismiss()
        XCTAssertNil(n.available)
    }

    func testBuildWithoutVersionNeverNotifiesAndNeverFetches() async {
        let http = RecordingHTTP(tags: ["v9.9.9"])
        let n = PortalSelfUpdate.notifier(running: nil, state: MemoryUpdateState(), http: http, testVersions: true)
        n.start()
        XCTAssertNil(n.available)
        XCTAssertTrue(http.urls.isEmpty)
    }

    func testFixtureRunsUseTheOfflineAnswer() async {
        let state = MemoryUpdateState()
        let checker = UpdateChecker(app: PortalSelfUpdate.app, running: SemanticVersion("1.0.0")!, store: state, http: PortalSelfUpdate.OfflineHTTP())
        let result = await checker.check()
        XCTAssertEqual(result, .none)
        do { _ = try await PortalSelfUpdate.OfflineHTTP().fetch(URLRequest(url: URL(string: "https://example.invalid")!)); XCTFail() } catch {}
    }

    func testRunningVersionReadsTheBundleMarker() {
        XCTAssertNil(PortalSelfUpdate.runningVersion(bundle: Bundle(for: PortalSelfUpdateTests.self)))   // a test bundle has no short version
    }
}
