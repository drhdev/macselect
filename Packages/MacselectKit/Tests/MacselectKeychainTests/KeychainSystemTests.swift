import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectKeychain

/// Stage 2: real keychain with the prefix `local.macselect.test.<UUID>`. Only runs via
/// `scripts/test-env/run-system-tests.sh` (Phase T, step T1). Every item is recorded in the ledger before it is
/// created and deleted again at the end.
@Suite(.tags(.system), .enabled(if: SystemTests.isEnabled))
struct KeychainSystemTests {
    let prefix = KeychainServicePrefix.test()

    @Test func imagePasswordRoundTrip() async throws {
        let store = KeychainSecretStore(prefix: prefix)
        let key = SecretKey.imagePassword(.default, version: 1)
        try recordInLedger(key)

        var thrown: (any Error)?
        do {
            #expect(try await store.secret(for: key) == nil)
            try await store.store(SecretData("first"), for: key)
            #expect(try await store.secret(for: key)?.matches(SecretData("first")) == true)
            try await store.store(SecretData("second"), for: key)
            #expect(try await store.secret(for: key)?.matches(SecretData("second")) == true)
        } catch {
            thrown = error
        }
        try await store.deleteSecret(for: key)
        #expect(try await store.secret(for: key) == nil)
        if let thrown { throw thrown }
    }

    @Test func networkCredentialRoundTrip() async throws {
        let store = KeychainSecretStore(prefix: prefix)
        let url = try #require(URL(string: "smb://macselect-test.invalid/macselect-test"))
        let key = SecretKey.networkCredential(url: url, username: "macselect-test")
        try recordInLedger(key)

        var thrown: (any Error)?
        do {
            try await store.store(SecretData("credential"), for: key)
            #expect(try await store.secret(for: key)?.matches(SecretData("credential")) == true)
        } catch {
            thrown = error
        }
        try await store.deleteSecret(for: key)
        #expect(try await store.secret(for: key) == nil)
        if let thrown { throw thrown }
    }

    // MARK: - Ledger

    /// Appends a JSON line (kind, identifier, path) before the item is created.
    private func recordInLedger(_ key: SecretKey) throws {
        let ledgerURL = try #require(SystemTests.ledgerURL)
        let builder = KeychainQueryBuilder(prefix: prefix)
        let entry: [String: String]
        switch key {
        case .imagePassword(let ref, let version):
            let account = KeychainQueryBuilder.account(for: ref, version: version)
            entry = [
                "kind": "keychain-generic-password",
                "identifier": "\(builder.imagePasswordService)/\(account)",
                "path": "",
            ]
        case .networkCredential(let url, let username):
            entry = [
                "kind": "keychain-internet-password",
                "identifier": "\(prefix.rawValue)/\(username)@\(url.absoluteString)",
                "path": "",
            ]
        }
        var line = try JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys])
        line.append(UInt8(ascii: "\n"))
        if !FileManager.default.fileExists(atPath: ledgerURL.path(percentEncoded: false)) {
            try Data().write(to: ledgerURL, options: .atomic)
        }
        let handle = try FileHandle(forWritingTo: ledgerURL)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }
}
