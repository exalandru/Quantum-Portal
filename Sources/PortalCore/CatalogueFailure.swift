import Foundation
import QuantumStore

/// How a failed catalogue refresh is shown. The cached catalogue stays in use in both cases.
public enum CatalogueFailure: Sendable, Equatable {
    /// The network or the server did not deliver a catalogue.
    case offline
    /// A catalogue arrived and was refused (rollback, conflict, not canonical, too long or malformed).
    case refused

    public static func classify(_ error: Error) -> CatalogueFailure {
        if error is FormatError { return .refused }
        switch error as? StoreError {
        case .catalogueRollback?, .catalogueConflict?, .notCanonical?, .integrity?: return .refused
        default: return .offline
        }
    }

    /// Text of the tag in the window toolbar and in Settings.
    public var tagText: String {
        switch self {
        case .offline: return "Offline"
        case .refused: return "Catalogue refused"
        }
    }
}
