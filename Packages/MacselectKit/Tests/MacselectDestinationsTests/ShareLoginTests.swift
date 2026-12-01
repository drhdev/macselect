import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDestinations

@Suite("Share credentials")
struct ShareLoginTests {
    private func resolve(_ text: String, username: String?, secrets: [SecretKey: SecretData] = [:]) async throws
        -> ShareLogin
    {
        let url = try #require(URL(string: text))
        return try await ShareLogin.resolve(
            for: ShareAddress(url: url), url: url, username: username, secrets: InMemorySecretStore(secrets: secrets))
    }

    @Test func nfsNeedsNoLogin() async throws {
        let login = try await resolve("nfs://nas.local/volume1", username: "tester")
        #expect(login.description == "none")
    }

    @Test func smbWithoutUserIsGuest() async throws {
        #expect(try await resolve("smb://nas.local/backup", username: nil).description == "guest")
        #expect(try await resolve("smb://nas.local/backup", username: "  ").description == "guest")
    }

    @Test func smbUserReadsPasswordFromKeychain() async throws {
        let url = try #require(URL(string: "smb://nas.local/backup"))
        let login = try await resolve(
            "smb://nas.local/backup", username: "tester",
            secrets: [.networkCredential(url: url, username: "tester"): SecretData("pw")])
        guard case .user(let name, let password) = login else {
            Issue.record("Expected a user login")
            return
        }
        #expect(name == "tester")
        #expect(password.matches(SecretData("pw")))
        #expect(!login.description.contains("pw"))
    }

    @Test func userFromURLIsUsedWhenDestinationHasNone() async throws {
        let url = try #require(URL(string: "smb://tester@nas.local/backup"))
        let login = try await resolve(
            "smb://tester@nas.local/backup", username: nil,
            secrets: [.networkCredential(url: url, username: "tester"): SecretData("pw")])
        #expect(login.description == "user tester")
    }

    @Test func missingPasswordThrows() async throws {
        await #expect(throws: MacselectError.passwordMissing) {
            _ = try await resolve("smb://nas.local/backup", username: "tester")
        }
    }

    @Test func emptyPasswordCountsAsMissing() async throws {
        let url = try #require(URL(string: "smb://nas.local/backup"))
        await #expect(throws: MacselectError.passwordMissing) {
            _ = try await resolve(
                "smb://nas.local/backup", username: "tester",
                secrets: [.networkCredential(url: url, username: "tester"): SecretData("")])
        }
    }
}
