import Foundation

/// Pure decision of the Move Store confirm sheet (decision D-c).
public enum MoveStoreCheck: Equatable, Sendable {
    case ok(bytes: Int64, free: Int64)
    case sameLocation
    case insufficient(needed: Int64, free: Int64)
    case freeSpaceUnknown

    public var allowed: Bool { if case .ok = self { return true }; return false }

    /// - Parameters:
    ///   - bytesToCopy: bytes of `blobs/` and `tmp/` at the current location.
    ///   - targetFree: free space of the target volume (nil when it cannot be read).
    public static func assess(bytesToCopy: Int64, targetFree: Int64?, sameLocation: Bool) -> MoveStoreCheck {
        if sameLocation { return .sameLocation }
        guard let free = targetFree else { return .freeSpaceUnknown }
        return free >= bytesToCopy ? .ok(bytes: bytesToCopy, free: free) : .insufficient(needed: bytesToCopy, free: free)
    }

    /// Text of the refusal; nil when allowed.
    public func refusal(format: (Int64) -> String = Library.formatBytes) -> String? {
        switch self {
        case .ok: return nil
        case .sameLocation: return "The model files are already stored there."
        case .freeSpaceUnknown: return "The free space of that location could not be read."
        case .insufficient(let needed, let free):
            return "Not enough free space: \(format(needed)) to copy, \(format(free)) free."
        }
    }

    /// What the confirmation says besides the copy-and-check sentence: the Kit holds the store lock for the whole move and
    /// copies `blobs/` only.
    public static let confirmationNotes = [
        "Other Quantum apps wait until the move is finished.",
        "Downloads that are not finished start again after the move.",
    ]

    /// "Quit a, b first." for a relocation refused because live leases exist.
    public static func quitMessage(bundleIds: [String]) -> String {
        bundleIds.isEmpty ? "Quit the apps that use the models first." : "Quit \(bundleIds.joined(separator: ", ")) first."
    }
}
