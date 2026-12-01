import Foundation
import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectEngine

@Suite("RuleSuggester")
struct RuleSuggesterTests {
    let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)
    let folder = "/Users/test/Documents/Enpass Exports"

    private func file(_ name: String, directory: Bool = false) -> FileItem {
        FileItem(url: URL(filePath: "\(folder)/\(name)"), name: name, isDirectory: directory, size: 1)
    }

    @Test func detectsDatedFamily() throws {
        let added = file("Enpass_2026-11-30.json")
        let siblings = [
            file("Enpass_2026-10-01.json"), file("Enpass_2026-11-15.json"), added, file("notes.txt"),
            file("Enpass_2026-11-30.csv"),
        ]
        let suggestion = try #require(RuleSuggester().suggestion(for: added, siblings: siblings, home: home))
        #expect(suggestion.label == "Enpass")
        #expect(suggestion.matchCount == 3)
        #expect(suggestion.rule.patterns == ["Enpass_*.json"])
        #expect(suggestion.rule.source == SourceRef(path: "~/Documents/Enpass Exports"))
        #expect(suggestion.rule.selection == .newest(1))
        #expect(suggestion.rule.syntax == .glob)
        #expect(suggestion.rule.maxAgeDays == 30)
        #expect(!suggestion.rule.recursive)
    }

    @Test func suggestedPatternMatchesTheFamily() throws {
        let added = file("Backup 20261130T2000.zip")
        let suggestion = try #require(
            RuleSuggester().suggestion(for: added, siblings: [file("Backup 20261101T0800.zip")], home: home))
        let pattern = try NamePattern(patterns: suggestion.rule.patterns, syntax: .glob, label: "")
        #expect(suggestion.rule.patterns == ["Backup *.zip"])
        #expect(pattern.matches("Backup 20261130T2000.zip"))
        #expect(!pattern.matches("Other 20261130.zip"))
    }

    @Test(arguments: [
        ("notes.txt", "notes2.txt"),  // no variable part
        ("20261130.json", "20261101.json"),  // no fixed text
        ("Report_2026_final_v2.pdf", "Report_2025_final_v2.pdf"),  // variable part contains letters
    ])
    func noSuggestionForOrdinaryNames(name: String, sibling: String) {
        let added = file(name)
        #expect(RuleSuggester().suggestion(for: added, siblings: [added, file(sibling)], home: home) == nil)
    }

    @Test func singleFileIsNoFamily() {
        let added = file("Enpass_2026-11-30.json")
        #expect(RuleSuggester().suggestion(for: added, siblings: [added, file("Enpass.json")], home: home) == nil)
    }

    @Test func foldersAreIgnored() {
        let added = file("Enpass_2026-11-30.json")
        let siblings = [file("Enpass_2026-11-01.json", directory: true)]
        #expect(RuleSuggester().suggestion(for: added, siblings: siblings, home: home) == nil)
        #expect(RuleSuggester().suggestion(for: file("Data_2026", directory: true), siblings: [], home: home) == nil)
    }

    @Test func minimumFamilySizeIsConfigurable() {
        let added = file("Log_01.txt")
        let siblings = [file("Log_02.txt")]
        #expect(RuleSuggester(minimumFamilySize: 3).suggestion(for: added, siblings: siblings, home: home) == nil)
        #expect(RuleSuggester(minimumFamilySize: 2).suggestion(for: added, siblings: siblings, home: home) != nil)
    }

    @Test func globCharactersAreEscaped() throws {
        let added = file("Shot [raw]_001.png")
        let suggestion = try #require(
            RuleSuggester().suggestion(for: added, siblings: [file("Shot [raw]_002.png")], home: home))
        #expect(suggestion.rule.patterns == [#"Shot \[raw\]_*.png"#])
        let pattern = try NamePattern(patterns: suggestion.rule.patterns, syntax: .glob, label: "")
        #expect(pattern.matches("Shot [raw]_003.png"))
    }

    @Test func numericExtensionBelongsToVariablePart() throws {
        let added = file("system.log.2026")
        let suggestion = try #require(
            RuleSuggester().suggestion(for: added, siblings: [file("system.log.2025")], home: home))
        #expect(suggestion.rule.patterns == ["system.log.*"])
        #expect(suggestion.label == "system.log")
    }
}
