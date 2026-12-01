import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Source filter and Turn Filter into Rule")
struct SourceFilterTests {
    let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)
    let now = Date(timeIntervalSince1970: 1_796_000_000)
    let folder = SourcePath.folder(path: "/Users/test/Documents/Enpass")

    private func file(_ name: String, daysAgo: Double, isDirectory: Bool = false, isPackage: Bool = false) -> FileItem {
        FileItem(
            url: folder.appending(path: name), name: name, isDirectory: isDirectory, isPackage: isPackage, size: 100,
            modificationDate: now.addingTimeInterval(-daysAgo * 86_400))
    }

    private var items: [FileItem] {
        [
            file("Enpass_2026-10-01.json", daysAgo: 60),
            file("Enpass_2026-11-15.json", daysAgo: 15),
            file("Enpass_2026-11-30.json", daysAgo: 1),
            file("notes.txt", daysAgo: 2),
            file("archive.json", daysAgo: 0, isDirectory: true),
            file("Vault.json", daysAgo: 3, isDirectory: true, isPackage: true),
        ]
    }

    @Test func emptyFilterMatchesNothing() {
        let filter = SourceFilter(text: "   ")
        #expect(!filter.isActive)
        #expect(filter.pattern == nil)
        #expect(filter.matches(in: items, now: now).isEmpty)
    }

    @Test func plainTextMeansNameContains() {
        let filter = SourceFilter(text: ".json")
        #expect(filter.pattern == "*.json*")
        let names = filter.matches(in: items, now: now).map(\.name)
        #expect(names == ["Enpass_2026-10-01.json", "Enpass_2026-11-15.json", "Enpass_2026-11-30.json", "Vault.json"])
    }

    @Test func globCharactersAreUsedAsPattern() {
        let filter = SourceFilter(text: "Enpass_*.json")
        #expect(filter.pattern == "Enpass_*.json")
        #expect(filter.matches(in: items, now: now).count == 3)
        #expect(SourceFilter(text: "enpass_*").matches(in: items, now: now).isEmpty)
    }

    @Test func newestKeepsTheNewestMatches() {
        let filter = SourceFilter(text: "Enpass_*", scope: .newest, newestCount: 2)
        #expect(filter.selection == .newest(2))
        let names = filter.matches(in: items, now: now).map(\.name)
        #expect(names == ["Enpass_2026-11-30.json", "Enpass_2026-11-15.json"])
    }

    @Test func modifiedWithinUsesTheReferenceDate() {
        let filter = SourceFilter(text: "Enpass_*", scope: .modifiedWithin, days: 30)
        #expect(filter.selection == .modifiedWithin(days: 30))
        #expect(filter.matches(in: items, now: now).count == 2)
    }

    @Test func countsBelowOneAreClamped() {
        #expect(SourceFilter(text: "x", scope: .newest, newestCount: 0).selection == .newest(1))
        #expect(SourceFilter(text: "x", scope: .modifiedWithin, days: -4).selection == .modifiedWithin(days: 1))
    }

    @Test func editorHighlightsMatchesOfTheVisibleFolder() {
        let editor = EditorModel(sourceLocation: folder)
        editor.sourceContents = items
        let matches = editor.sourceFilterMatches(SourceFilter(text: "notes"), now: now)
        #expect(matches == [folder.appending(path: "notes.txt")])
    }

    @Test func turnFilterIntoRuleOffersTheRule() {
        let editor = EditorModel(sourceLocation: folder)
        editor.sourceContents = items
        let filter = SourceFilter(text: "Enpass_*.json", scope: .newest, newestCount: 1)
        #expect(editor.canTurnIntoRule(filter))
        editor.turnFilterIntoRule(filter, home: home, now: now, suggester: StubRuleSuggester())
        let suggestion = editor.ruleSuggestion
        #expect(suggestion?.rule.source.path == "~/Documents/Enpass")
        #expect(suggestion?.rule.patterns == ["Enpass_*.json"])
        #expect(suggestion?.rule.selection == .newest(1))
        #expect(suggestion?.rule.recursive == false)
        #expect(suggestion?.matchCount == 1)
        #expect(suggestion?.label.contains("Enpass_*.json") == true)
    }

    @Test func withoutFilterTheSuggesterIsAskedAboutTheSelectedFile() {
        let editor = EditorModel(sourceLocation: folder)
        editor.sourceContents = items
        let proposed = RuleSuggestion(
            label: "Enpass exports",
            rule: Rule(source: SourceRef(path: "~/Documents/Enpass"), patterns: ["Enpass_*.json"]), matchCount: 3)
        editor.sourceSelection = [folder.appending(path: "Enpass_2026-11-30.json")]
        editor.turnFilterIntoRule(
            SourceFilter(text: ""), home: home, now: now, suggester: StubRuleSuggester(suggestion: proposed))
        #expect(editor.ruleSuggestion == proposed)
    }

    @Test func withoutFilterAndFileNothingIsOffered() {
        let editor = EditorModel(sourceLocation: folder)
        editor.sourceContents = items
        editor.sourceSelection = [folder.appending(path: "archive.json")]
        let filter = SourceFilter(text: "")
        #expect(!editor.canTurnIntoRule(filter))
        let proposed = RuleSuggestion(
            label: "x", rule: Rule(source: SourceRef(path: "~"), patterns: ["*"]), matchCount: 1)
        editor.turnFilterIntoRule(filter, home: home, now: now, suggester: StubRuleSuggester(suggestion: proposed))
        #expect(editor.ruleSuggestion == nil)
    }
}
