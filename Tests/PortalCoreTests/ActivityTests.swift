import Foundation
import Testing
import PortalCore

private func entry(_ title: String, at t: TimeInterval, kind: ActivityEntry.Kind = .get, result: ActivityEntry.Result = .ok) -> ActivityEntry {
    ActivityEntry(kind: kind, result: result, title: title, finishedAt: Date(timeIntervalSince1970: 1_800_000_000 + t))
}

private func tempFile() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("qp-activity-\(UUID().uuidString)", isDirectory: true)
        .appendingPathComponent("activity.json")
}

@Suite struct ActivityTests {
    @Test func newestFirst() {
        var log = ActivityLog()
        log.record(entry("a", at: 1)); log.record(entry("c", at: 3)); log.record(entry("b", at: 2))
        #expect(log.entries.map(\.title) == ["c", "b", "a"])
        log.record(entry("same time as c", at: 3))
        #expect(log.entries.first?.title == "same time as c")
    }

    @Test func capAt200DropsTheOldest() {
        var log = ActivityLog()
        for i in 0..<250 { log.record(entry("e\(i)", at: Double(i))) }
        #expect(log.entries.count == 200)
        #expect(log.entries.first?.title == "e249")
        #expect(log.entries.last?.title == "e50")
        #expect(ActivityLog(entries: (0..<300).map { entry("x\($0)", at: Double($0)) }).entries.count == 200)
    }

    @Test func roundTrip() throws {
        let url = tempFile(); defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var log = ActivityLog()
        log.record(ActivityEntry(kind: .change, result: .failed, title: "t", error: "disk full", bytes: 42, duration: 1.5,
                                 finishedAt: Date(timeIntervalSince1970: 1_800_000_100), modelId: "m", variant: "q6", fromVariant: "q4"))
        log.record(entry("older", at: -5, kind: .remove))
        try ActivityStore.save(log, to: url)
        let back = ActivityStore.load(from: url)
        #expect(back == log)
        #expect(back.entries[0].canRetry)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("quantum-portal-activity/1"))
        #expect(!FileManager.default.fileExists(atPath: url.appendingPathExtension("bad").path))
    }

    @Test func missingFileIsEmptyWithoutBad() {
        let url = tempFile()
        #expect(ActivityStore.load(from: url).entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.appendingPathExtension("bad").path))
    }

    @Test func corruptFileStartsEmptyAndIsKeptAsBad() throws {
        let url = tempFile(); defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: url)
        #expect(ActivityStore.load(from: url).entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try String(contentsOf: url.appendingPathExtension("bad"), encoding: .utf8) == "{ not json")
        // wrong schema counts as corrupt too
        try Data(#"{"schema":"other/9","entries":[]}"#.utf8).write(to: url)
        #expect(ActivityStore.load(from: url).entries.isEmpty)
        #expect(try String(contentsOf: url.appendingPathExtension("bad"), encoding: .utf8).contains("other/9"))
    }

    @Test func durations() {
        #expect(ActivityText.duration(0.2) == "<1 s")
        #expect(ActivityText.duration(13.4) == "13 s")
        #expect(ActivityText.duration(125) == "2 min 5 s")
        #expect(ActivityText.duration(120) == "2 min")
        #expect(ActivityText.duration(3780) == "1 h 3 min")
    }

    @Test func titles() {
        #expect(ActivityText.got(model: "SeedVR2 3B", variant: "q4", apps: ["Quantum Video Upscaler"]) == "SeedVR2 3B q4 installed for Quantum Video Upscaler")
        #expect(ActivityText.got(model: "Real-ESRGAN x4plus", variant: "native", apps: ["A", "B"]) == "Real-ESRGAN x4plus installed for A and B")
        #expect(ActivityText.switched(model: "M", from: "q4", to: "q6") == "M switched from q4 to q6")
    }
}

@Suite struct MoveStoreCheckTests {
    @Test func insufficientSpaceIsRefusedWithTheNumbers() {
        let c = MoveStoreCheck.assess(bytesToCopy: 5_000_000_000, targetFree: 3_000_000_000, sameLocation: false)
        #expect(c == .insufficient(needed: 5_000_000_000, free: 3_000_000_000))
        #expect(!c.allowed)
        #expect(c.refusal(format: { "\($0) B" }) == "Not enough free space: 5000000000 B to copy, 3000000000 B free.")
    }

    @Test func enoughSpaceIsAllowedIncludingExactFit() {
        #expect(MoveStoreCheck.assess(bytesToCopy: 10, targetFree: 10, sameLocation: false).allowed)
        #expect(MoveStoreCheck.assess(bytesToCopy: 0, targetFree: 0, sameLocation: false).refusal() == nil)
    }

    @Test func sameLocationAndUnknownFreeSpaceAreRefused() {
        #expect(MoveStoreCheck.assess(bytesToCopy: 1, targetFree: 100, sameLocation: true) == .sameLocation)
        #expect(MoveStoreCheck.assess(bytesToCopy: 1, targetFree: nil, sameLocation: false) == .freeSpaceUnknown)
    }

    @Test func quitMessage() {
        #expect(MoveStoreCheck.quitMessage(bundleIds: ["a.b", "c.d"]) == "Quit a.b, c.d first.")
    }
}

@Suite struct HFTokenTests {
    @Test func keychainRoundTripUsesItsOwnService() throws {
        let store = HFTokenStore(service: "com.exalandru.portal.hf.test-\(UUID().uuidString)")
        defer { try? store.remove() }
        #expect(!store.exists())
        try store.save("  value-1\n")
        #expect(store.exists())
        #expect(store.read() == "value-1")
        try store.save("value-2")
        #expect(store.read() == "value-2")
        try store.remove()
        #expect(!store.exists() && store.read() == nil)
        try store.remove()   // removing twice is fine
    }

    @Test func cacheHoldsAndClears() {
        let c = HFTokenCache("a")
        #expect(c.token == "a")
        c.token = nil
        #expect(c.token == nil)
    }
}
