import Foundation
import MacselectPorts

/// Estimates password strength from an entropy approximation. Pure logic, works on the bytes directly so the
/// password never becomes a `String`.
///
/// Every character contributes `log2(pool)` bits, where the pool is the sum of the character classes used
/// (lowercase 26, uppercase 26, digits 10, ASCII symbols 33, non-ASCII 100). Characters seen before count half,
/// an immediate repetition or a step in a sequence (`aa`, `ab`, `21`) counts one bit. Common passwords, also with
/// leading or trailing digits and symbols (`Password123!`), are weak.
struct PasswordStrengthEstimator: Sendable {
    /// Below this many characters a password is always weak.
    static let minimumLength = 8
    /// A password needs at least this many characters to be strong.
    static let strongMinimumLength = 12

    static let commonPasswords: Set<[UInt8]> = Set(
        [
            "password", "passwort", "qwerty", "qwertz", "letmein", "admin", "welcome", "willkommen", "macselect",
            "iloveyou", "monkey", "dragon", "abc", "secret", "geheim", "hallo", "test", "master", "login",
            "sunshine", "football", "baseball", "princess", "shadow", "superman", "trustno",
        ].map { Array($0.utf8) })

    func strength(of password: SecretData) -> PasswordStrength {
        password.withUnsafeBytes { bytes in
            let bits = Self.entropyBits(of: bytes)
            let length = Self.characterCount(of: bytes)
            if length < Self.minimumLength || Self.isCommon(bytes) {
                return .weak
            }
            switch bits {
            case ..<40: return .weak
            case ..<60: return .fair
            case ..<80: return .good
            default: return length >= Self.strongMinimumLength ? .strong : .good
            }
        }
    }

    // MARK: - Analysis

    /// Number of characters (UTF-8 continuation bytes are not counted).
    static func characterCount(of bytes: UnsafeRawBufferPointer) -> Int {
        bytes.reduce(0) { count, byte in isContinuation(byte) ? count : count + 1 }
    }

    /// Approximate entropy in bits.
    static func entropyBits(of bytes: UnsafeRawBufferPointer) -> Double {
        let classes = Set(bytes.compactMap(characterClass(of:)))
        let pool = classes.reduce(0) { $0 + $1.poolSize }
        guard pool > 0 else { return 0 }
        let fullBits = log2(Double(pool))

        var seen = Set<UInt8>()
        var previous: UInt8?
        var bits = 0.0
        for byte in bytes where !isContinuation(byte) {
            if let previous, isRepetitionOrSequence(previous, byte) {
                bits += 1
            } else if seen.contains(byte) {
                bits += fullBits / 2
            } else {
                bits += fullBits
            }
            seen.insert(byte)
            previous = byte
        }
        return bits
    }

    /// `true` when the letters of the password, after trimming non-letters at both ends, are a common password.
    static func isCommon(_ bytes: UnsafeRawBufferPointer) -> Bool {
        var lowercased = bytes.map { isUppercase($0) ? $0 + 32 : $0 }
        while let first = lowercased.first, !isLowercase(first) { lowercased.removeFirst() }
        while let last = lowercased.last, !isLowercase(last) { lowercased.removeLast() }
        defer { lowercased.indices.forEach { lowercased[$0] = 0 } }
        return commonPasswords.contains(lowercased)
    }

    // MARK: - Character classes

    enum CharacterClass: Hashable {
        case lowercase, uppercase, digit, symbol, nonASCII

        var poolSize: Int {
            switch self {
            case .lowercase, .uppercase: 26
            case .digit: 10
            case .symbol: 33
            case .nonASCII: 100
            }
        }
    }

    static func characterClass(of byte: UInt8) -> CharacterClass? {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"): .lowercase
        case UInt8(ascii: "A")...UInt8(ascii: "Z"): .uppercase
        case UInt8(ascii: "0")...UInt8(ascii: "9"): .digit
        case 0x20...0x7E: .symbol
        case 0xC0...: .nonASCII
        default: nil
        }
    }

    private static func isRepetitionOrSequence(_ previous: UInt8, _ current: UInt8) -> Bool {
        if previous == current { return true }
        guard previous < 0x80, current < 0x80,
            let previousClass = characterClass(of: previous), previousClass != .symbol,
            previousClass == characterClass(of: current)
        else { return false }
        return abs(Int(previous) - Int(current)) == 1
    }

    private static func isContinuation(_ byte: UInt8) -> Bool { byte & 0xC0 == 0x80 }
    private static func isLowercase(_ byte: UInt8) -> Bool { characterClass(of: byte) == .lowercase }
    private static func isUppercase(_ byte: UInt8) -> Bool { characterClass(of: byte) == .uppercase }
}
