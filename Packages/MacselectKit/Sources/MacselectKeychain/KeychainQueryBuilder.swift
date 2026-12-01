import Foundation
import MacselectModel
import MacselectPorts
import Security

/// Builds the attribute dictionaries for the Security framework. Pure: it never calls the keychain,
/// so it is fully covered by stage-1 tests.
///
/// - Image passwords are generic passwords: service `<prefix>.image-password`, account
///   `default.v<version>` or `collection.<UUID>.v<version>`.
/// - Network credentials are internet passwords: server, protocol, port, path and account from the share URL.
///   Internet passwords have no service attribute, so the prefix goes into the security domain, which is part of
///   the item's primary key. Items of different prefixes therefore never collide.
struct KeychainQueryBuilder: Sendable {
    let prefix: KeychainServicePrefix

    /// Service of all image passwords.
    var imagePasswordService: String { "\(prefix.rawValue).image-password" }

    // MARK: - Queries

    /// Attributes that identify the item of `key` (its primary key), without return or value keys.
    func identity(for key: SecretKey) throws(MacselectError) -> [String: Any] {
        switch key {
        case .imagePassword(let ref, let version):
            return [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: imagePasswordService,
                kSecAttrAccount as String: Self.account(for: ref, version: version),
            ]
        case .networkCredential(let url, let username):
            let share = try NetworkShare(url: url)
            var query: [String: Any] = [
                kSecClass as String: kSecClassInternetPassword,
                kSecAttrSecurityDomain as String: prefix.rawValue,
                kSecAttrServer as String: share.host,
                kSecAttrAccount as String: username,
            ]
            if let securityProtocol = share.securityProtocol {
                query[kSecAttrProtocol as String] = securityProtocol
            }
            if let port = share.port {
                query[kSecAttrPort as String] = port
            }
            if let path = share.path {
                query[kSecAttrPath as String] = path
            }
            return query
        }
    }

    /// Query that returns the secret data of `key`.
    func readQuery(for key: SecretKey) throws(MacselectError) -> [String: Any] {
        var query = try identity(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        return query
    }

    /// Attributes of a new item: identity, a readable label and the secret.
    func addAttributes(for key: SecretKey, secret: SecretData) throws(MacselectError) -> [String: Any] {
        var attributes = try identity(for: key)
        attributes[kSecAttrLabel as String] = label(for: key)
        attributes[kSecValueData as String] = Self.data(of: secret)
        return attributes
    }

    /// Attributes that replace the secret of an existing item.
    func updateAttributes(secret: SecretData) -> [String: Any] {
        [kSecValueData as String: Self.data(of: secret)]
    }

    /// Query that deletes the item of `key`.
    func deleteQuery(for key: SecretKey) throws(MacselectError) -> [String: Any] {
        try identity(for: key)
    }

    // MARK: - Helpers

    /// Account of an image password, e.g. `default.v2` or `collection.<UUID>.v1`.
    static func account(for ref: PasswordRef, version: Int) -> String {
        switch ref {
        case .default: "default.v\(version)"
        case .collection(let id, _): "collection.\(id.rawValue.uuidString).v\(version)"
        }
    }

    /// Label shown in Keychain Access. Never contains the secret.
    func label(for key: SecretKey) -> String {
        switch key {
        case .imagePassword(.default, let version):
            "macselect default image password (version \(version))"
        case .imagePassword(.collection(let id, _), let version):
            "macselect image password \(id.rawValue.uuidString) (version \(version))"
        case .networkCredential(let url, _):
            "macselect network share \(url.absoluteString)"
        }
    }

    private static func data(of secret: SecretData) -> Data {
        secret.withUnsafeBytes { Data($0) }
    }
}

// MARK: - NetworkShare

/// The parts of a share URL that identify an internet password.
struct NetworkShare: Equatable, Sendable {
    let host: String
    let port: Int?
    let path: String?
    /// One of the `kSecAttrProtocol…` constants, `nil` for schemes the keychain has no constant for (e.g. NFS).
    let securityProtocol: String?

    init(url: URL) throws(MacselectError) {
        guard let host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty else {
            throw .keychainFailed(status: errSecParam)
        }
        self.host = host
        port = url.port
        var path = url.path(percentEncoded: false)
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        self.path = path.isEmpty || path == "/" ? nil : path
        securityProtocol =
            switch url.scheme?.lowercased() {
            case "smb", "cifs": kSecAttrProtocolSMB as String
            case "afp": kSecAttrProtocolAFP as String
            default: nil
            }
    }
}
