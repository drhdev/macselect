import Foundation
import MacselectModel
import MacselectPorts
import Security
import os

/// `SecretStoring` backed by the user's keychain (concept §7.7, §12.3, §12.4).
///
/// Image passwords are generic passwords, one item per password version; network credentials are internet
/// passwords. Every item is scoped by a `KeychainServicePrefix`. Secrets are only handled as `SecretData` and are
/// never logged.
public struct KeychainSecretStore: SecretStoring {
    private static let logger = Logger(subsystem: "local.macselect", category: "keychain")

    private let queries: KeychainQueryBuilder
    private let keychain: any KeychainServicing

    /// Creates a store for the given prefix. Tests use `.test()`; the composition root picks `.release` or
    /// `.development` depending on the bundle identifier.
    public init(prefix: KeychainServicePrefix) {
        self.init(prefix: prefix, keychain: SystemKeychain())
    }

    init(prefix: KeychainServicePrefix, keychain: any KeychainServicing) {
        queries = KeychainQueryBuilder(prefix: prefix)
        self.keychain = keychain
    }

    // MARK: - SecretStoring

    /// Reads the secret of `key`; `nil` when none is stored.
    public func secret(for key: SecretKey) async throws(MacselectError) -> SecretData? {
        let query = try queries.readQuery(for: key)
        let (status, data) = keychain.copyData(query)
        switch status {
        case errSecSuccess:
            guard let data else { throw failure(errSecDecode, action: "read", key: key) }
            return SecretData(bytes: Array(data))
        case errSecItemNotFound:
            return nil
        default:
            throw failure(status, action: "read", key: key)
        }
    }

    /// Stores `secret` for `key`, replacing an existing one.
    public func store(_ secret: SecretData, for key: SecretKey) async throws(MacselectError) {
        let status = keychain.add(try queries.addAttributes(for: key, secret: secret))
        switch status {
        case errSecSuccess:
            Self.logger.info("Stored a \(Self.kind(of: key), privacy: .public)")
        case errSecDuplicateItem:
            let updateStatus = keychain.update(
                try queries.identity(for: key), with: queries.updateAttributes(secret: secret))
            guard updateStatus == errSecSuccess else { throw failure(updateStatus, action: "update", key: key) }
            Self.logger.info("Replaced a \(Self.kind(of: key), privacy: .public)")
        default:
            throw failure(status, action: "add", key: key)
        }
    }

    /// Deletes the secret of `key`. Deleting a secret that does not exist succeeds.
    public func deleteSecret(for key: SecretKey) async throws(MacselectError) {
        let status = keychain.delete(try queries.deleteQuery(for: key))
        switch status {
        case errSecSuccess:
            Self.logger.info("Deleted a \(Self.kind(of: key), privacy: .public)")
        case errSecItemNotFound:
            return
        default:
            throw failure(status, action: "delete", key: key)
        }
    }

    // MARK: - Helpers

    private func failure(_ status: OSStatus, action: StaticString, key: SecretKey) -> MacselectError {
        Self.logger.error(
            "Keychain \(action, privacy: .public) of a \(Self.kind(of: key), privacy: .public) failed: \(status)")
        return .keychainFailed(status: status)
    }

    /// What kind of item a key names, for logs. Contains no account, host or secret.
    private static func kind(of key: SecretKey) -> String {
        switch key {
        case .imagePassword: "image password"
        case .networkCredential: "network credential"
        }
    }
}
