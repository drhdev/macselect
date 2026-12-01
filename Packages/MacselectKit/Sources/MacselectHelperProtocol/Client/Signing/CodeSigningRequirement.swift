/// Builds the code signing requirement each side of the XPC connection demands from the other.
///
/// macselect is signed with a self-made local certificate ("macselect Local Signing"), not with an Apple
/// Developer ID, so there is no team identifier and no Apple anchor to rely on. The requirement is therefore
/// team-independent and pins the **exact signing certificate** of the running program itself:
///
///     (identifier "local.macselect.app" or identifier "local.macselect.cli")
///         and certificate leaf = H"<SHA-1 of our own leaf certificate>"
///
/// A program passes only if it has the expected identifier **and** was signed with the same private key
/// as the checking program. A certificate with the same common name made by someone else does not match.
///
/// Ad hoc signed development builds have no certificate. For them the requirement pins the code directory
/// hashes of the counterpart binaries inside the same app bundle:
///
///     identifier "local.macselect.app.dev" and cdhash H"<app cdhash>"
///
/// Without a certificate and without a known counterpart the requirement is `nil` and the connection is
/// refused (fail closed).
public enum CodeSigningRequirement {
    /// Builds the requirement text.
    /// - Parameters:
    ///   - identifiers: allowed signing identifiers of the counterpart.
    ///   - leafCertificateSHA1: lowercase hex SHA-1 of the own leaf certificate, if signed with one.
    ///   - cdHashes: lowercase hex code directory hashes of the counterparts, for ad hoc builds.
    /// - Returns: the requirement, or `nil` when nothing trustworthy can be pinned or an input is malformed.
    public static func make(identifiers: [String], leafCertificateSHA1: String?, cdHashes: [String]) -> String? {
        guard !identifiers.isEmpty, identifiers.allSatisfy(isIdentifier) else { return nil }
        let identifierClause = disjunction(identifiers.map { "identifier \"\($0)\"" })
        if let leafCertificateSHA1 {
            guard isHex(leafCertificateSHA1, length: 40) else { return nil }
            return "\(identifierClause) and certificate leaf = H\"\(leafCertificateSHA1)\""
        }
        guard !cdHashes.isEmpty, cdHashes.allSatisfy({ isHex($0, length: 40) }) else { return nil }
        return "\(identifierClause) and \(disjunction(cdHashes.map { "cdhash H\"\($0)\"" }))"
    }

    private static func disjunction(_ terms: [String]) -> String {
        terms.count == 1 ? terms[0] : "(" + terms.joined(separator: " or ") + ")"
    }

    /// Reverse DNS identifier: letters, digits, `.` and `-` only, so nothing can break out of the quotes.
    static func isIdentifier(_ text: String) -> Bool {
        !text.isEmpty
            && text.utf8.allSatisfy { byte in
                (byte >= 0x61 && byte <= 0x7A) || (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x30 && byte <= 0x39)
                    || byte == 0x2E || byte == 0x2D
            }
    }

    static func isHex(_ text: String, length: Int) -> Bool {
        text.utf8.count == length && text.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }
    }
}
