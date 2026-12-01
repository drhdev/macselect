import Foundation
import Testing

@testable import MacselectEngine

@Suite("FileNameSanitizer")
struct FileNameSanitizerTests {
    let sanitizer = FileNameSanitizer()

    @Test(arguments: [
        ("a/b\\c:d*e?f\"g<h>i|j.dmg", "a-b-c-d-e-f-g-h-i-j.dmg"),
        ("  name.dmg  ", "name.dmg"),
        ("..hidden.dmg", "hidden.dmg"),
        ("trailing...", "trailing"),
        ("tab\there\u{0}.dmg", "tab-here-.dmg"),
        ("", "macselect"),
        ("   ", "macselect"),
        (".dmg", "dmg"),
        ("Schlüssel & Zertifikate.dmg", "Schlüssel & Zertifikate.dmg"),
    ])
    func sanitizes(input: String, expected: String) {
        #expect(sanitizer.sanitize(input) == expected)
    }

    @Test func normalizesToPrecomposedForm() {
        let decomposed = "Re\u{301}sume\u{301}.dmg"
        #expect(Array(sanitizer.sanitize(decomposed).unicodeScalars) == Array("Résumé.dmg".unicodeScalars))
    }

    @Test func shortensLongNamesAndKeepsExtension() {
        let long = String(repeating: "ä", count: 300) + ".dmg"
        let result = sanitizer.sanitize(long)
        #expect(result.hasSuffix("ä.dmg"))
        #expect(result.utf8.count <= FileNameSanitizer.defaultMaximumBytes)
        #expect((result + ".partial").utf8.count <= 255)
    }

    @Test func customLimit() {
        let result = FileNameSanitizer(maximumBytes: 20).sanitize("abcdefghijklmnopqrstuvwxyz.dmg")
        #expect(result == "abcdefghijklmnop.dmg")
    }
}
