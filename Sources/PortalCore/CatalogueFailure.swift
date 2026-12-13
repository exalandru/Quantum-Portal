import Foundation
import QuantumStore

/// How a failed catalogue refresh is shown. The cached catalogue stays in use in both cases.
public enum CatalogueFailure: Sendable, Equatable {
    /// The network or the server did not deliver a catalogue.
    case offline
    /// A catalogue arrived and was refused (rollback, conflict, not canonical, too long or malformed).
    case refused
    /// The catalogue or the store needs a newer Quantum Portal. Neither offline nor refused: the data is fine.
    case updateRequired

    public static func classify(_ error: Error) -> CatalogueFailure {
        if error is FormatError { return .refused }
        switch error as? StoreError {
        case .updateRequired?: return .updateRequired
        case .catalogueRollback?, .catalogueConflict?, .notCanonical?, .integrity?: return .refused
        default: return .offline
        }
    }

    /// Text of the tag in the window toolbar and in Settings.
    public var tagText: String {
        switch self {
        case .offline: return "Offline"
        case .refused: return "Catalogue refused"
        case .updateRequired: return "Update Quantum Portal"
        }
    }

    /// The sentence behind the tag (cause, then what to do); nil for the two cases whose tag says it all.
    /// Not the Kit's `localizedDescription`: that one sends the reader to Quantum Portal, which is this app.
    public var sentence: String? {
        switch self {
        case .updateRequired:
            return "This version of Quantum Portal cannot read the model catalogue or the model store. Update Quantum Portal, then try again."
        case .offline, .refused: return nil
        }
    }

    /// \"N models need a newer version of Quantum Portal.\" for the entries the catalogue reader left out; nil for none.
    public static func skippedEntriesLine(count: Int) -> String? {
        count <= 0 ? nil : count == 1 ? "1 model needs a newer version of Quantum Portal."
                                      : "\(count) models need a newer version of Quantum Portal."
    }
}
