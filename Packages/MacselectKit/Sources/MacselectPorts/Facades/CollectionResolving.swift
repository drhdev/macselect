import Foundation
import MacselectModel

/// Resolves a collection into concrete entries with target paths, status and totals (concept §4.4).
/// Implemented by A1. Results are cached and recomputed only on change; callers debounce (CLAUDE.md 3a).
public protocol CollectionResolving: Sendable {
    func resolve(_ collection: BackupCollection) async throws(MacselectError) -> ResolvedCollection
}

/// A proposed rule for a family of similar file names, e.g. `Enpass_2026-11-30.json` (concept §6.0).
public struct RuleSuggestion: Hashable, Sendable {
    public var label: String
    public var rule: Rule
    /// Files in the folder the rule currently matches.
    public var matchCount: Int

    public init(label: String, rule: Rule, matchCount: Int) {
        self.label = label
        self.rule = rule
        self.matchCount = matchCount
    }
}

/// Detects file families and proposes a rule. Implemented by A1, pure logic.
public protocol RuleSuggesting: Sendable {
    /// - Parameters:
    ///   - file: the file the user just added.
    ///   - siblings: the other items in the same folder.
    ///   - home: the user's home folder, to store the rule folder with `~`.
    /// - Returns: a rule for the file family, or `nil` when the name does not look like one.
    func suggestion(for file: FileItem, siblings: [FileItem], home: URL) -> RuleSuggestion?
}
