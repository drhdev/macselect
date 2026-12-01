import Foundation
import MacselectModel
import Testing

@testable import MacselectUI

@Suite("StatusLevel")
struct StatusLevelTests {
    @Test(arguments: StatusLevel.allCases)
    func everyLevelHasSymbol(level: StatusLevel) {
        #expect(!level.symbolName.isEmpty)
    }

    @Test func entryStatusMapsToLevels() {
        #expect(EntryStatus.ok.level == .ok)
        #expect(EntryStatus.missing.level == .error)
        #expect(EntryStatus.stale(days: 40).level == .warning)
        #expect(EntryStatus.needsRoot.level == .info)
    }

    @Test func labelsHaveGermanText() {
        var label = EntryStatus.missing.label
        label.locale = Locale(identifier: "de")
        #expect(String(localized: label) == "Nicht gefunden")
    }
}

@Suite("Lokalisierung UI")
struct UILocalizationTests {
    @Test func englishTranslationIsUsed() {
        var resource = EntryStatus.stale(days: 40).label
        resource.locale = Locale(identifier: "en")
        #expect(String(localized: resource) == "Unchanged for 40 days")
    }
}
