import Foundation
import MacselectModel

/// Identifies a secret in the keychain.
public enum SecretKey: Hashable, Sendable {
    /// Password of the images of a collection or the default password, by version.
    case imagePassword(PasswordRef, version: Int)
    /// Password for a network share.
    case networkCredential(url: URL, username: String)

    /// The key of a collection's own password in version `version`. Ref and key carry the same version, so
    /// every caller builds the same key (keychain account `collection.<UUID>.v<n>`, E18).
    public static func collectionPassword(_ id: CollectionID, version: Int) -> SecretKey {
        .imagePassword(.collection(id, version: version), version: version)
    }
}

/// Reads and writes secrets in the keychain. Implemented by A6. The service prefix is configurable,
/// tests use `local.macselect.test.<UUID>`.
public protocol SecretStoring: Sendable {
    /// Returns `nil` when no secret is stored.
    func secret(for key: SecretKey) async throws(MacselectError) -> SecretData?
    func store(_ secret: SecretData, for key: SecretKey) async throws(MacselectError)
    func deleteSecret(for key: SecretKey) async throws(MacselectError)
}

/// Strength estimate shown next to password fields.
public enum PasswordStrength: Int, Hashable, Sendable, Comparable, CaseIterable {
    case weak, fair, good, strong

    public static func < (lhs: PasswordStrength, rhs: PasswordStrength) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Password generator and strength estimate. Implemented by A6, pure logic.
public protocol PasswordAssisting: Sendable {
    func generatePassword() -> SecretData
    func strength(of password: SecretData) -> PasswordStrength
}
