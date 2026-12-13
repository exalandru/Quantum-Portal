import Foundation

/// The sentence a user reads for a failed operation. Never a Swift dump of the error: a `LocalizedError` (every
/// `StoreError` and `FormatError` of the Kit, `AppInstallError`) speaks for itself, a `URLError` has its system text, and
/// anything else gets one neutral sentence.
public enum UserMessage {
    public static let fallback = "Something went wrong. Try again."

    public static func text(_ error: Error) -> String {
        if let e = error as? LocalizedError, let text = e.errorDescription, !text.isEmpty { return text }
        if let e = error as? URLError { return e.localizedDescription }
        return fallback
    }
}
