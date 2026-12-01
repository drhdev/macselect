import MacselectPorts

/// `PasswordAssisting` for the password fields and the onboarding assistant (decision E8): generates random
/// passwords with `SecRandomCopyBytes` and estimates strength. Pure logic apart from the random source.
public struct PasswordAssistant: PasswordAssisting {
    private let generator: PasswordGenerator
    private let estimator = PasswordStrengthEstimator()

    /// Creates an assistant that uses the system's secure random generator.
    public init() {
        generator = PasswordGenerator()
    }

    init(generator: PasswordGenerator) {
        self.generator = generator
    }

    /// A new random password: four hyphen-separated groups of six unambiguous characters (about 140 bits).
    public func generatePassword() -> SecretData {
        generator.generate()
    }

    /// Strength estimate shown next to password fields.
    public func strength(of password: SecretData) -> PasswordStrength {
        estimator.strength(of: password)
    }
}
