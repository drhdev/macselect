import MacselectModel

/// The "whose name [ends with ▾] [.json]" part of the rule sentence (concept §6.3), translated to and from
/// the rule's glob or regex patterns. Several values are separated by commas: `.json, .csv`.
nonisolated struct RuleNameCondition: Hashable, Sendable {
    enum Match: String, CaseIterable, Hashable, Sendable {
        case endsWith
        case beginsWith
        case contains
        /// The glob patterns as they are, e.g. `Enpass_*.json`.
        case matchesPattern
        case matchesRegex
    }

    var match: Match
    var text: String

    init(match: Match, text: String) {
        self.match = match
        self.text = text
    }

    /// Reads the condition from a rule's patterns. Patterns that fit none of the simple forms are shown as
    /// glob patterns. Several regular expressions are combined into one alternation.
    init(patterns: [String], syntax: Rule.PatternSyntax) {
        if syntax == .regex {
            self.init(match: .matchesRegex, text: patterns.joined(separator: "|"))
            return
        }
        guard !patterns.isEmpty else {
            self.init(match: .matchesPattern, text: "")
            return
        }
        for match in [Match.contains, .endsWith, .beginsWith] {
            let values = patterns.compactMap { Self.value(of: $0, for: match) }
            if values.count == patterns.count {
                self.init(match: match, text: values.joined(separator: ", "))
                return
            }
        }
        self.init(match: .matchesPattern, text: patterns.joined(separator: ", "))
    }

    /// The pattern syntax for the rule.
    var syntax: Rule.PatternSyntax { match == .matchesRegex ? .regex : .glob }

    /// The rule's patterns. An empty text matches every name.
    var patterns: [String] {
        if match == .matchesRegex {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            return [trimmed.isEmpty ? ".*" : trimmed]
        }
        let values = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !values.isEmpty else { return ["*"] }
        return values.map { value in
            switch match {
            case .endsWith: "*" + value
            case .beginsWith: value + "*"
            case .contains: "*" + value + "*"
            case .matchesPattern, .matchesRegex: value
            }
        }
    }

    /// Writes the condition into `rule`.
    func apply(to rule: inout Rule) {
        rule.patterns = patterns
        rule.syntax = syntax
    }

    // MARK: - Parsing

    private static let globCharacters: Set<Character> = ["*", "?", "[", "]", "{", "}"]

    /// The plain value of `pattern` if it has the form of `match`, e.g. `.json` for `*.json` and `endsWith`.
    private static func value(of pattern: String, for match: Match) -> String? {
        let inner: Substring
        switch match {
        case .endsWith:
            guard pattern.hasPrefix("*") else { return nil }
            inner = pattern.dropFirst()
        case .beginsWith:
            guard pattern.hasSuffix("*") else { return nil }
            inner = pattern.dropLast()
        case .contains:
            guard pattern.count > 2, pattern.hasPrefix("*"), pattern.hasSuffix("*") else { return nil }
            inner = pattern.dropFirst().dropLast()
        case .matchesPattern, .matchesRegex:
            return nil
        }
        guard !inner.isEmpty, !inner.contains(where: globCharacters.contains), !inner.contains(",") else { return nil }
        return String(inner)
    }
}
