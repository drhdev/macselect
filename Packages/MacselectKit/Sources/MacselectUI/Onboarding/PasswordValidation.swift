import Foundation
import MacselectPorts

/// Result of checking a new password and its confirmation, shared by the setup assistant and the settings.
enum PasswordValidation: Hashable, Sendable {
    case empty
    case tooWeak
    case mismatch
    case acceptable

    /// Checks a password entered twice. Weak passwords are rejected, everything from `fair` on is accepted.
    /// - Parameters:
    ///   - password: the first entry.
    ///   - confirmation: the repeated entry.
    ///   - strength: the estimate of `PasswordAssisting` for `password`, `nil` while empty.
    /// - Returns: the first problem found, or `acceptable`.
    static func check(password: String, confirmation: String, strength: PasswordStrength?) -> PasswordValidation {
        guard !password.isEmpty else { return .empty }
        guard let strength, strength > .weak else { return .tooWeak }
        guard password == confirmation else { return .mismatch }
        return .acceptable
    }

    var isAcceptable: Bool { self == .acceptable }

    /// Hint shown under the fields; `nil` when nothing needs to be said.
    var hint: LocalizedStringResource? {
        switch self {
        case .empty: nil
        case .tooWeak: LocalizedStringResource("This password is too easy to guess.", bundle: .macselectUI)
        case .mismatch: LocalizedStringResource("The two passwords do not match.", bundle: .macselectUI)
        case .acceptable: nil
        }
    }
}

extension SecretData {
    /// The secret as text, only to show a freshly generated password once so the user can save it.
    var revealedText: String {
        withUnsafeBytes { String(decoding: $0, as: UTF8.self) }
    }
}
