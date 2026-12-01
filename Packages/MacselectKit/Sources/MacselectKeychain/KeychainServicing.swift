import Foundation
import Security

/// The four `SecItem` calls, so the store logic can be tested against a fake without touching the keychain.
protocol KeychainServicing: Sendable {
    func add(_ attributes: [String: Any]) -> OSStatus
    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus
    /// Returns the status and, on success, the item's data.
    func copyData(_ query: [String: Any]) -> (status: OSStatus, data: Data?)
    func delete(_ query: [String: Any]) -> OSStatus
}

/// The real keychain of the logged-in user (file-based login keychain).
///
/// The data protection keychain is not used: it needs a keychain access group entitlement, and the app runs
/// with Hardened Runtime and no entitlements (decision E14). The login keychain's ACL trusts the creating app's
/// code signature (concept §7.7).
struct SystemKeychain: KeychainServicing {
    func add(_ attributes: [String: Any]) -> OSStatus {
        SecItemAdd(attributes as CFDictionary, nil)
    }

    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    func copyData(_ query: [String: Any]) -> (status: OSStatus, data: Data?) {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result as? Data)
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        SecItemDelete(query as CFDictionary)
    }
}
