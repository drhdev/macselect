import Foundation
import MacselectModel
import MacselectPorts
import Security
import Synchronization
import Testing

@testable import MacselectKeychain

/// Store logic against a scripted fake. No `SecItem` call is executed.
@Suite struct KeychainSecretStoreTests {
    let key = SecretKey.imagePassword(.default, version: 1)

    @Test func readReturnsStoredData() async throws {
        let keychain = ScriptedKeychain(copyResult: (errSecSuccess, Data("secret".utf8)))
        let store = KeychainSecretStore(prefix: .test(), keychain: keychain)
        let secret = try await store.secret(for: key)
        #expect(secret?.matches(SecretData("secret")) == true)
        #expect(keychain.calls == [.copy(account: "default.v1")])
    }

    @Test func readOfMissingItemReturnsNil() async throws {
        let store = KeychainSecretStore(
            prefix: .test(), keychain: ScriptedKeychain(copyResult: (errSecItemNotFound, nil)))
        #expect(try await store.secret(for: key) == nil)
    }

    @Test func readWithoutDataFails() async {
        let store = KeychainSecretStore(prefix: .test(), keychain: ScriptedKeychain(copyResult: (errSecSuccess, nil)))
        await #expect(throws: MacselectError.keychainFailed(status: errSecDecode)) {
            try await store.secret(for: key)
        }
    }

    @Test func readErrorIsMapped() async {
        let store = KeychainSecretStore(
            prefix: .test(), keychain: ScriptedKeychain(copyResult: (errSecInteractionNotAllowed, nil)))
        await #expect(throws: MacselectError.keychainFailed(status: errSecInteractionNotAllowed)) {
            try await store.secret(for: key)
        }
    }

    @Test func storeAddsNewItem() async throws {
        let keychain = ScriptedKeychain()
        try await KeychainSecretStore(prefix: .test(), keychain: keychain).store(SecretData("pw"), for: key)
        #expect(keychain.calls == [.add(account: "default.v1", hasData: true)])
    }

    @Test func storeReplacesExistingItem() async throws {
        let keychain = ScriptedKeychain(addStatus: errSecDuplicateItem)
        try await KeychainSecretStore(prefix: .test(), keychain: keychain).store(SecretData("pw"), for: key)
        #expect(keychain.calls == [.add(account: "default.v1", hasData: true), .update(account: "default.v1")])
    }

    @Test func failedReplaceIsReported() async {
        let keychain = ScriptedKeychain(addStatus: errSecDuplicateItem, updateStatus: errSecAuthFailed)
        let store = KeychainSecretStore(prefix: .test(), keychain: keychain)
        await #expect(throws: MacselectError.keychainFailed(status: errSecAuthFailed)) {
            try await store.store(SecretData("pw"), for: key)
        }
    }

    @Test func failedAddIsReported() async {
        let store = KeychainSecretStore(prefix: .test(), keychain: ScriptedKeychain(addStatus: errSecUserCanceled))
        await #expect(throws: MacselectError.keychainFailed(status: errSecUserCanceled)) {
            try await store.store(SecretData("pw"), for: key)
        }
    }

    @Test func deleteSucceeds() async throws {
        let keychain = ScriptedKeychain()
        try await KeychainSecretStore(prefix: .test(), keychain: keychain).deleteSecret(for: key)
        #expect(keychain.calls == [.delete(account: "default.v1")])
    }

    @Test func deleteOfMissingItemSucceeds() async throws {
        let store = KeychainSecretStore(prefix: .test(), keychain: ScriptedKeychain(deleteStatus: errSecItemNotFound))
        try await store.deleteSecret(for: key)
    }

    @Test func deleteErrorIsMapped() async {
        let store = KeychainSecretStore(prefix: .test(), keychain: ScriptedKeychain(deleteStatus: errSecAuthFailed))
        await #expect(throws: MacselectError.keychainFailed(status: errSecAuthFailed)) {
            try await store.deleteSecret(for: key)
        }
    }

    @Test func invalidNetworkURLNeverReachesTheKeychain() async throws {
        let keychain = ScriptedKeychain()
        let store = KeychainSecretStore(prefix: .test(), keychain: keychain)
        let url = try #require(URL(string: "smb:/nohost"))
        await #expect(throws: MacselectError.keychainFailed(status: errSecParam)) {
            try await store.store(SecretData("pw"), for: .networkCredential(url: url, username: "u"))
        }
        #expect(keychain.calls.isEmpty)
    }

    @Test func errorTextNeverContainsTheSecret() async {
        let store = KeychainSecretStore(prefix: .test(), keychain: ScriptedKeychain(addStatus: errSecAuthFailed))
        do {
            try await store.store(SecretData("hunter2"), for: key)
            Issue.record("Expected an error")
        } catch {
            #expect(!String(describing: error).contains("hunter2"))
            #expect(error.technicalDetail?.contains("hunter2") != true)
        }
    }
}

// MARK: - ScriptedKeychain

/// Returns scripted statuses and records which calls were made (without secret values).
private final class ScriptedKeychain: KeychainServicing {
    enum Call: Equatable {
        case add(account: String?, hasData: Bool)
        case update(account: String?)
        case copy(account: String?)
        case delete(account: String?)
    }

    private let addStatus: OSStatus
    private let updateStatus: OSStatus
    private let deleteStatus: OSStatus
    private let copyResult: (status: OSStatus, data: Data?)
    private let recorded = Mutex<[Call]>([])

    init(
        addStatus: OSStatus = errSecSuccess, updateStatus: OSStatus = errSecSuccess,
        deleteStatus: OSStatus = errSecSuccess, copyResult: (OSStatus, Data?) = (errSecItemNotFound, nil)
    ) {
        self.addStatus = addStatus
        self.updateStatus = updateStatus
        self.deleteStatus = deleteStatus
        self.copyResult = copyResult
    }

    var calls: [Call] { recorded.withLock { $0 } }

    func add(_ attributes: [String: Any]) -> OSStatus {
        record(.add(account: account(attributes), hasData: attributes[kSecValueData as String] is Data))
        return addStatus
    }

    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus {
        record(.update(account: account(query)))
        return updateStatus
    }

    func copyData(_ query: [String: Any]) -> (status: OSStatus, data: Data?) {
        record(.copy(account: account(query)))
        return copyResult
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        record(.delete(account: account(query)))
        return deleteStatus
    }

    private func account(_ dictionary: [String: Any]) -> String? {
        dictionary[kSecAttrAccount as String] as? String
    }

    private func record(_ call: Call) {
        recorded.withLock { $0.append(call) }
    }
}
