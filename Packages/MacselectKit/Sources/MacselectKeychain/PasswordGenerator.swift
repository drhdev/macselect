import MacselectPorts
import Security

/// Generates random image passwords with `SecRandomCopyBytes` (decision E8).
///
/// Format: four groups of six characters separated by hyphens, e.g. `Kp7xQm-a3RtzW-…`. The alphabet leaves out
/// look-alike characters (`0 O 1 l I`) so the password can be typed from a printout when restoring. 24 characters
/// from 57 symbols give about 140 bits of entropy. Characters are drawn by rejection sampling, so every symbol is
/// equally likely.
struct PasswordGenerator: Sendable {
    /// Returns `count` random bytes, or `nil` when the source fails.
    typealias RandomSource = @Sendable (_ count: Int) -> [UInt8]?

    static let alphabet: [UInt8] = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789".utf8)
    static let groupCount = 4
    static let groupLength = 6
    static let separator = UInt8(ascii: "-")

    /// Largest multiple of the alphabet size not above 256; bytes at or above it are discarded.
    static let acceptanceLimit = 256 / alphabet.count * alphabet.count

    private let randomSource: RandomSource

    init(randomSource: @escaping RandomSource = PasswordGenerator.secureRandomBytes) {
        self.randomSource = randomSource
    }

    func generate() -> SecretData {
        let characterCount = Self.groupCount * Self.groupLength
        var characters: [UInt8] = []
        characters.reserveCapacity(characterCount)
        while characters.count < characterCount {
            let batch = randomSource(32) ?? Self.fallbackRandomBytes(32)
            for byte in batch where Int(byte) < Self.acceptanceLimit && characters.count < characterCount {
                characters.append(Self.alphabet[Int(byte) % Self.alphabet.count])
            }
        }

        var password: [UInt8] = []
        password.reserveCapacity(characterCount + Self.groupCount - 1)
        for (index, character) in characters.enumerated() {
            if index > 0, index.isMultiple(of: Self.groupLength) {
                password.append(Self.separator)
            }
            password.append(character)
        }
        characters.indices.forEach { characters[$0] = 0 }
        return SecretData(bytes: password)
    }

    // MARK: - Random sources

    /// Bytes from the system's cryptographically secure generator.
    static func secureRandomBytes(_ count: Int) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = bytes.withUnsafeMutableBytes { buffer -> Int32 in
            guard let baseAddress = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, count, baseAddress)
        }
        return status == errSecSuccess ? bytes : nil
    }

    /// Used only if `SecRandomCopyBytes` fails; `SystemRandomNumberGenerator` is also cryptographically secure.
    private static func fallbackRandomBytes(_ count: Int) -> [UInt8] {
        var generator = SystemRandomNumberGenerator()
        return (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    }
}
