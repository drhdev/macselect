import MacselectModel
import MacselectPorts

/// Builds the stdin content for `hdiutil`: every passphrase null-terminated, in the order hdiutil reads them.
enum PassphraseInput {
    /// - Parameter passphrases: e.g. `[old, new]` for `chpass -oldstdinpass -newstdinpass`.
    /// - Returns: the concatenated, null-terminated passphrases.
    /// - Throws: `.passwordMissing` if any passphrase is empty.
    static func make(_ passphrases: [SecretData]) throws(MacselectError) -> SecretData {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(passphrases.reduce(0) { $0 + $1.count + 1 })
        for passphrase in passphrases {
            guard !passphrase.isEmpty else { throw .passwordMissing }
            passphrase.withUnsafeBytes { bytes.append(contentsOf: $0) }
            bytes.append(0)
        }
        return SecretData(bytes: bytes)
    }
}
