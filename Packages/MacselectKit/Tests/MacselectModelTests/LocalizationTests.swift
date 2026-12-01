import Foundation
import Testing

@testable import MacselectModel

@Suite("Error message localization")
struct LocalizationTests {
    @Test func englishIsSourceLanguage() {
        var message = MacselectError.sourceMissing(path: "~/a.txt").message
        message.locale = Locale(identifier: "en")
        #expect(String(localized: message) == "“~/a.txt” was not found.")
    }

    @Test func germanUsesPositionalArguments() {
        var message = MacselectError.processFailed(executable: "hdiutil", exitCode: 1, detail: "").message
        message.locale = Locale(identifier: "de")
        #expect(String(localized: message) == "hdiutil ist mit Fehler 1 beendet worden.")
    }
}
