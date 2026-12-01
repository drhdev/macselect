import Foundation
import MacselectPorts
import Synchronization
import Testing

@testable import MacselectKeychain

@Suite struct PasswordGeneratorTests {
    @Test func formatIsFourGroupsOfSix() {
        let password = bytes(of: PasswordAssistant().generatePassword())
        #expect(password.count == 27)
        let groups = password.split(separator: UInt8(ascii: "-"), omittingEmptySubsequences: false)
        #expect(groups.count == 4)
        #expect(groups.allSatisfy { $0.count == 6 })
        #expect(groups.joined().allSatisfy { PasswordGenerator.alphabet.contains($0) })
    }

    @Test func alphabetHasNoLookAlikes() {
        for character in "0O1lI" {
            #expect(!PasswordGenerator.alphabet.contains(UInt8(ascii: character.unicodeScalars.first ?? " ")))
        }
        #expect(PasswordGenerator.alphabet.count == 57)
        #expect(Set(PasswordGenerator.alphabet).count == 57)
        #expect(PasswordGenerator.acceptanceLimit == 228)
    }

    @Test func generatedPasswordsDiffer() {
        let assistant = PasswordAssistant()
        let passwords = (0..<50).map { _ in bytes(of: assistant.generatePassword()) }
        #expect(Set(passwords).count == 50)
    }

    @Test func generatedPasswordsAreStrong() {
        let assistant = PasswordAssistant()
        for _ in 0..<100 {
            #expect(assistant.strength(of: assistant.generatePassword()) == .strong)
        }
    }

    @Test func mapsBytesToAlphabet() {
        let generator = PasswordGenerator { count in (0..<count).map { UInt8($0) } }
        let password = bytes(of: generator.generate())
        #expect(password == Array("ABCDEF-GHJKLM-NPQRST-UVWXYZ".utf8))
    }

    @Test func rejectsBytesAboveTheLimitForUniformity() {
        // 228...255 would bias the first symbols; they must be skipped.
        let generator = PasswordGenerator { count in
            (0..<count).map { $0.isMultiple(of: 2) ? 255 : 57 }
        }
        let password = bytes(of: generator.generate())
        #expect(password.filter { $0 != UInt8(ascii: "-") }.allSatisfy { $0 == UInt8(ascii: "A") })
    }

    @Test func fallsBackWhenTheRandomSourceFails() {
        let calls = Mutex(0)
        let generator = PasswordGenerator { _ in
            calls.withLock { $0 += 1 }
            return nil
        }
        let password = bytes(of: generator.generate())
        #expect(password.count == 27)
        #expect(calls.withLock { $0 } >= 1)
    }

    @Test func secureRandomBytesReturnsRequestedCount() {
        #expect(PasswordGenerator.secureRandomBytes(32)?.count == 32)
    }
}

@Suite struct PasswordStrengthTests {
    let assistant = PasswordAssistant()

    @Test(arguments: [
        "", "a", "Ab1!xyz", "password", "Password123!", "QWERTZ2026", "12345678", "abcdefghijkl", "aaaaaaaaaaaaaaaa",
        "abcabcabcabcabc", "macselect", "!!Geheim!!",
    ])
    func weakPasswords(_ password: String) {
        #expect(assistant.strength(of: SecretData(password)) == .weak)
    }

    @Test(arguments: ["Sommer2026", "Kx9mPq2z", "bluefish42"])
    func fairPasswords(_ password: String) {
        #expect(assistant.strength(of: SecretData(password)) == .fair)
    }

    @Test(arguments: ["Tr0ub4dor&3", "Gx7!kP2qZ#", "Sommer2026!"])
    func goodPasswords(_ password: String) {
        #expect(assistant.strength(of: SecretData(password)) == .good)
    }

    @Test(arguments: ["correct horse battery staple", "Kp7xQm-a3RtzW-9bNcHv-Ed4FgJ", "ÜberMäßigGrößerSchlüssel"])
    func strongPasswords(_ password: String) {
        #expect(assistant.strength(of: SecretData(password)) == .strong)
    }

    @Test func longerIsNeverWeaker() {
        var previous = PasswordStrength.weak
        var password = ""
        for character in "Kp7xQm#a3RtzW9bNcHv" {
            password.append(character)
            let strength = assistant.strength(of: SecretData(password))
            #expect(strength >= previous)
            previous = strength
        }
        #expect(previous == .strong)
    }

    @Test func multiByteCharactersCountOnce() {
        SecretData("äöü").withUnsafeBytes { buffer in
            #expect(buffer.count == 6)
            #expect(PasswordStrengthEstimator.characterCount(of: buffer) == 3)
        }
    }

    @Test func sequencesAndRepetitionsCountOneBit() {
        SecretData("abcd").withUnsafeBytes { buffer in
            let bits = PasswordStrengthEstimator.entropyBits(of: buffer)
            #expect(abs(bits - (log2(26.0) + 3)) < 0.001)
        }
    }

    @Test func shortPasswordIsWeakEvenWithAllClasses() {
        #expect(assistant.strength(of: SecretData("aB3$xY7")) == .weak)
    }
}

private func bytes(of secret: SecretData) -> [UInt8] {
    secret.withUnsafeBytes { Array($0) }
}
