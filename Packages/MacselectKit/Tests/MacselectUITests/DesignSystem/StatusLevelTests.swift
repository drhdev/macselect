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

    @Test func labelsHaveEnglishSourceText() {
        var label = EntryStatus.missing.label
        label.locale = Locale(identifier: "en")
        #expect(String(localized: label) == "Not found")
    }
}

@Suite("UI localization")
struct UILocalizationTests {
    @Test func germanTranslationIsUsed() {
        var resource = EntryStatus.stale(days: 40).label
        resource.locale = Locale(identifier: "de")
        #expect(String(localized: resource) == "Seit 40 Tagen unverändert")
    }
}
