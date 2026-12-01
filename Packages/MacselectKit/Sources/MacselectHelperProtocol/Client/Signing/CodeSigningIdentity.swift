import CryptoKit
import Foundation
import Security
import os

/// Reads signing information of the running program and of binaries next to it (Security framework).
public enum CodeSigningIdentity {
    private static let logger = Logger(subsystem: "local.macselect", category: "HelperSigning")

    /// Lowercase hex SHA-1 of the leaf certificate the running program is signed with; `nil` for ad hoc
    /// signatures or when the information cannot be read.
    public static func ownLeafCertificateSHA1() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode) == errSecSuccess, let staticCode else {
            return nil
        }
        return leafCertificateSHA1(of: staticCode)
    }

    /// Signing identifier of the running program (for a command-line tool without `Info.plist` this is
    /// the only place its identifier is recorded).
    /// - Returns: the identifier, or `nil` when the information cannot be read.
    public static func ownSigningIdentifier() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf(SecCSFlags(), &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, SecCSFlags(), &staticCode) == errSecSuccess, let staticCode,
            let info = signingInformation(of: staticCode)
        else { return nil }
        return info[kSecCodeInfoIdentifier as String] as? String
    }

    /// Code directory hash of the binary or bundle at `url`.
    /// - Parameter url: an app bundle or an executable.
    /// - Returns: lowercase hex; `nil` if unsigned or unreadable.
    public static func cdHash(at url: URL) -> String? {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, SecCSFlags(), &staticCode) == errSecSuccess,
            let staticCode, let info = signingInformation(of: staticCode),
            let unique = info[kSecCodeInfoUnique as String] as? Data
        else {
            logger.info("No cdhash for \(url.path(percentEncoded: false), privacy: .private)")
            return nil
        }
        return hex(unique)
    }

    /// Builds the requirement for the counterpart of the running program.
    /// - Parameters:
    ///   - identifiers: allowed signing identifiers of the counterpart.
    ///   - counterpartBinaries: counterpart binaries inside the same app bundle, pinned for ad hoc builds.
    /// - Returns: the requirement, or `nil` to refuse every connection.
    public static func requirement(forCounterpart identifiers: [String], counterpartBinaries: [URL]) -> String? {
        if let leaf = ownLeafCertificateSHA1() {
            return CodeSigningRequirement.make(identifiers: identifiers, leafCertificateSHA1: leaf, cdHashes: [])
        }
        let hashes = counterpartBinaries.compactMap(cdHash(at:))
        return CodeSigningRequirement.make(identifiers: identifiers, leafCertificateSHA1: nil, cdHashes: hashes)
    }

    // MARK: - Helpers

    private static func leafCertificateSHA1(of staticCode: SecStaticCode) -> String? {
        guard let info = signingInformation(of: staticCode),
            let certificates = info[kSecCodeInfoCertificates as String] as? [SecCertificate],
            let leaf = certificates.first
        else { return nil }
        let data = SecCertificateCopyData(leaf) as Data
        return hex(Data(Insecure.SHA1.hash(data: data)))
    }

    private static func signingInformation(of staticCode: SecStaticCode) -> [String: Any]? {
        var information: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &information) == errSecSuccess else { return nil }
        return information as? [String: Any]
    }

    private static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}
