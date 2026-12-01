import Foundation
import MacselectPorts

/// Validation of a new password typed twice. Holds no secret itself; the caller passes the field contents.
enum PasswordEntry {
    enum Problem: Hashable, Sendable {
        case empty
        case mismatch
    }

    /// The first problem with the entry, or `nil` if it can be saved.
    static func problem(password: SecretData, confirmation: SecretData) -> Problem? {
        if password.isEmpty { return .empty }
        if !password.matches(confirmation) { return .mismatch }
        return nil
    }

    static func message(for problem: Problem) -> LocalizedStringResource {
        switch problem {
        case .empty: LocalizedStringResource("Enter a password.", bundle: .macselectUI)
        case .mismatch: LocalizedStringResource("The passwords do not match.", bundle: .macselectUI)
        }
    }

    static func label(for strength: PasswordStrength) -> LocalizedStringResource {
        switch strength {
        case .weak: LocalizedStringResource("Weak", bundle: .macselectUI)
        case .fair: LocalizedStringResource("Fair", bundle: .macselectUI)
        case .good: LocalizedStringResource("Good", bundle: .macselectUI)
        case .strong: LocalizedStringResource("Strong", bundle: .macselectUI)
        }
    }

    /// Readable text of a generated password, so the user can copy it into a password manager.
    static func text(of secret: SecretData) -> String {
        secret.withUnsafeBytes { String(decoding: $0, as: UTF8.self) }
    }
}
