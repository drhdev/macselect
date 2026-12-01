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

    @Test(
        "New cases have English and German messages and a hint",
        arguments: [
            (
                MacselectError.invalidTreeEdit(reason: "x"), "This change to the target tree isn’t possible: x",
                "Diese Änderung am Zielbaum ist nicht möglich: x"
            ),
            (
                MacselectError.invalidFileNameTemplate(reason: "x"), "The file name pattern is invalid: x",
                "Das Muster für den Dateinamen ist ungültig: x"
            ),
            (
                MacselectError.settingsFileCorrupt(fileName: "settings.json"),
                "The settings file “settings.json” is damaged.", "Die Einstellungsdatei „settings.json“ ist beschädigt."
            ),
            (
                MacselectError.noDestinations(collectionName: "Notes"), "“Notes” has no destination to back up to.",
                "„Notes“ hat kein Ziel, auf das gesichert werden kann."
            ),
        ])
    func newCases(error: MacselectError, english: String, german: String) throws {
        var message = error.message
        message.locale = Locale(identifier: "en")
        #expect(String(localized: message) == english)
        message.locale = Locale(identifier: "de")
        #expect(String(localized: message) == german)
        var recovery = try #require(error.recovery)
        recovery.locale = Locale(identifier: "en")
        let englishRecovery = String(localized: recovery)
        recovery.locale = Locale(identifier: "de")
        #expect(!englishRecovery.isEmpty)
        #expect(String(localized: recovery) != englishRecovery)
    }
}
