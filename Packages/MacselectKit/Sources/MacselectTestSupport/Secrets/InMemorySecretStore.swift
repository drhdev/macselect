import MacselectModel
import MacselectPorts

/// A keychain in memory.
public actor InMemorySecretStore: SecretStoring {
    private var secrets: [SecretKey: SecretData] = [:]

    public init(secrets: [SecretKey: SecretData] = [:]) {
        self.secrets = secrets
    }

    public var storedKeys: Set<SecretKey> { Set(secrets.keys) }

    public func secret(for key: SecretKey) throws(MacselectError) -> SecretData? {
        secrets[key]
    }

    public func store(_ secret: SecretData, for key: SecretKey) throws(MacselectError) {
        secrets[key] = secret
    }

    public func deleteSecret(for key: SecretKey) throws(MacselectError) {
        secrets.removeValue(forKey: key)
    }
}

/// Deterministic password helper for tests and previews.
public struct FakePasswordAssistant: PasswordAssisting {
    public init() {}

    public func generatePassword() -> SecretData {
        SecretData("korrekt-pferd-batterie-heftklammer")
    }

    public func strength(of password: SecretData) -> PasswordStrength {
        switch password.count {
        case ..<8: .weak
        case ..<12: .fair
        case ..<20: .good
        default: .strong
        }
    }
}
