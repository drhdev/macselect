import MacselectModel
import Testing

@testable import MacselectUI

@Suite("Rule sentence: name condition")
struct RuleNameConditionTests {
    @Test(arguments: [
        (["*.json"], RuleNameCondition.Match.endsWith, ".json"),
        (["*.json", "*.csv"], .endsWith, ".json, .csv"),
        (["Enpass*"], .beginsWith, "Enpass"),
        (["*backup*"], .contains, "backup"),
        (["Enpass_*.json"], .matchesPattern, "Enpass_*.json"),
    ])
    func parsesGlobPatterns(patterns: [String], match: RuleNameCondition.Match, text: String) {
        let condition = RuleNameCondition(patterns: patterns, syntax: .glob)
        #expect(condition.match == match)
        #expect(condition.text == text)
        #expect(condition.patterns == patterns)
    }

    @Test func regexPatternsAreJoined() {
        let condition = RuleNameCondition(patterns: ["^a", "b$"], syntax: .regex)
        #expect(condition.match == .matchesRegex)
        #expect(condition.patterns == ["^a|b$"])
        #expect(condition.syntax == .regex)
    }

    @Test func emptyTextMatchesEverything() {
        #expect(RuleNameCondition(match: .endsWith, text: " , ").patterns == ["*"])
        #expect(RuleNameCondition(match: .matchesRegex, text: "").patterns == [".*"])
    }

    @Test func applyWritesPatternsAndSyntax() {
        var rule = Rule(source: SourceRef(path: "~/Downloads"), patterns: [".*"], syntax: .regex)
        RuleNameCondition(match: .endsWith, text: ".pdf").apply(to: &rule)
        #expect(rule.patterns == ["*.pdf"])
        #expect(rule.syntax == .glob)
    }
}
