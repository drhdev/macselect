import MacselectPorts
import Testing

@testable import MacselectUI

@Suite("PasswordEntry")
struct PasswordEntryTests {
    @Test func emptyPasswordIsRejected() {
        #expect(PasswordEntry.problem(password: SecretData(""), confirmation: SecretData("")) == .empty)
    }

    @Test func mismatchIsRejected() {
        #expect(PasswordEntry.problem(password: SecretData("abc"), confirmation: SecretData("abd")) == .mismatch)
    }

    @Test func matchingPasswordIsAccepted() {
        let problem = PasswordEntry.problem(
            password: SecretData("correct horse"), confirmation: SecretData("correct horse"))
        #expect(problem == nil)
    }

    @Test func generatedPasswordIsReadable() {
        #expect(PasswordEntry.text(of: SecretData("äb-12")) == "äb-12")
    }
}
