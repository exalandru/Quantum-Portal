import Foundation

/// Pure scheduling of model operations (decision D-e): at most `maxConcurrent` run, the rest wait in order,
/// one operation per key. A cancelled running operation keeps its slot until `finish` is called.
public struct OperationScheduler: Sendable, Equatable {
    public enum Enqueued: Sendable, Equatable { case started, queued, duplicate }
    public enum Cancelled: Sendable, Equatable { case wasQueued, wasRunning, unknown }

    public let maxConcurrent: Int
    public private(set) var running: [ModelKey] = []
    public private(set) var queued: [ModelKey] = []

    public init(maxConcurrent: Int = 2) { self.maxConcurrent = maxConcurrent }

    public mutating func enqueue(_ key: ModelKey) -> Enqueued {
        if running.contains(key) || queued.contains(key) { return .duplicate }
        if running.count < maxConcurrent { running.append(key); return .started }
        queued.append(key)
        return .queued
    }

    /// Removes a queued key. A running key is left in place: its task ends through `finish`.
    public mutating func cancel(_ key: ModelKey) -> Cancelled {
        if let i = queued.firstIndex(of: key) { queued.remove(at: i); return .wasQueued }
        return running.contains(key) ? .wasRunning : .unknown
    }

    /// Frees the slot of `key` and returns the keys that start now, in queue order.
    public mutating func finish(_ key: ModelKey) -> [ModelKey] {
        running.removeAll { $0 == key }
        queued.removeAll { $0 == key }
        var started: [ModelKey] = []
        while running.count < maxConcurrent, !queued.isEmpty {
            let next = queued.removeFirst()
            running.append(next)
            started.append(next)
        }
        return started
    }

    public func isActive(_ key: ModelKey) -> Bool { running.contains(key) || queued.contains(key) }
}
