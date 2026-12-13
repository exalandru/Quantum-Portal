import Foundation
import Security

/// The signature the suite's published apps carry: Developer ID of one team, notarized.
public enum SuiteSignature {
    /// A Team ID is ten letters or digits; anything else never reaches a requirement string.
    public static func isTeamID(_ s: String) -> Bool {
        s.count == 10 && s.unicodeScalars.allSatisfy { ("A"..."Z").contains($0) || ("0"..."9").contains($0) }
    }

    /// Developer ID Application of `teamID` (Apple's own designated-requirement form: the Developer ID intermediate and
    /// leaf markers), without the notarization clause. nil for a malformed id.
    public static func developerIDText(teamID: String) -> String? {
        guard isTeamID(teamID) else { return nil }
        return "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists"
            + " and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = \"\(teamID)\""
    }

    /// What an app must satisfy to be installed by a Developer ID signed Portal: the above, and notarized.
    public static func requirementText(teamID: String) -> String? {
        developerIDText(teamID: teamID).map { $0 + " and notarized" }
    }

    /// The team of the running code when it is signed with a Developer ID Application certificate; nil otherwise
    /// (ad-hoc, unsigned, or a development certificate, whose team must never be pinned).
    public static func ownDeveloperIDTeam() -> String? {
        var me: SecCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(me, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String,
              let text = developerIDText(teamID: team) else { return nil }
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess,
              SecStaticCodeCheckValidity(staticCode, [], requirement) == errSecSuccess else { return nil }
        return team
    }
}
