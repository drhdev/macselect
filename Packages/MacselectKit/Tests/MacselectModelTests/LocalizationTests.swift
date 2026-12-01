import Foundation
import Testing

@testable import MacselectModel

@Suite("Lokalisierung Fehlermeldungen")
struct LocalizationTests {
    @Test func germanIsSourceLanguage() {
        var message = MacselectError.sourceMissing(path: "~/a.txt").message
        message.locale = Locale(identifier: "de")
        #expect(String(localized: message) == "„~/a.txt“ wurde nicht gefunden.")
    }

    @Test func englishUsesPositionalArguments() {
        var message = MacselectError.processFailed(executable: "hdiutil", exitCode: 1, detail: "").message
        message.locale = Locale(identifier: "en")
        #expect(String(localized: message) == "hdiutil exited with error 1.")
    }
}
