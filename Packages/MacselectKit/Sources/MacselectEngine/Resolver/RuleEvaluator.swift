import Foundation
import MacselectModel
import MacselectPorts

/// Pure evaluation of a rule over the files of its folder (concept §4.3): pattern, sorting, selection
/// and the freshness check (concept §4.4).
struct RuleEvaluator {
    /// What a rule selects right now.
    struct Outcome: Equatable {
        /// Selected files, newest first; ties broken by path so the order is deterministic.
        var selected: [FileItem]
        /// Age in whole days of the newest match when it is older than the effective maximum age
        /// (`maxAgeDays`, else the default), otherwise `nil`.
        var staleDays: Int?
    }

    let rule: Rule
    let label: String
    let now: Date
    let calendar: Calendar
    /// Freshness warning for a rule without its own `maxAgeDays` (`AppSettings.defaultMaxAgeDays`).
    var defaultMaxAgeDays: Int? = nil

    /// The maximum age the freshness check uses: the rule's own value, else the default.
    var effectiveMaxAgeDays: Int? { rule.maxAgeDays ?? defaultMaxAgeDays }

    /// Selects the matching files among `candidates`.
    /// - Parameter candidates: files of the rule folder (folders are ignored), names relative to the folder.
    /// - Returns: the selected files and the freshness result.
    /// - Throws: `invalidRule` for a pattern that does not compile or a selection that makes no sense.
    func evaluate(_ candidates: [FileItem]) throws(MacselectError) -> Outcome {
        let pattern = try NamePattern(patterns: rule.patterns, syntax: rule.syntax, label: label)
        let matching = candidates.filter {
            !$0.isDirectory && !NamePattern.isExcluded($0.name, by: rule.exclude) && pattern.matches($0.name)
        }
        let sorted = matching.sorted(by: isNewer)
        let selected: [FileItem]
        switch rule.selection {
        case .all:
            selected = sorted
        case .newest(let count):
            guard count >= 1 else { throw .invalidRule(reason: label) }
            selected = Array(sorted.prefix(count))
        case .modifiedWithin(let days):
            guard days >= 0, let cutoff = calendar.date(byAdding: .day, value: -days, to: now) else {
                throw .invalidRule(reason: label)
            }
            selected = sorted.filter { date(of: $0) >= cutoff }
        }
        return Outcome(selected: selected, staleDays: staleDays(newest: sorted.first))
    }

    /// The date the rule sorts and selects by.
    func date(of item: FileItem) -> Date {
        let value =
            switch rule.sortKey {
            case .modificationDate: item.modificationDate
            case .creationDate: item.creationDate ?? item.modificationDate
            }
        return value ?? .distantPast
    }

    // MARK: Private

    private func isNewer(_ lhs: FileItem, _ rhs: FileItem) -> Bool {
        let left = date(of: lhs)
        let right = date(of: rhs)
        if left != right { return left > right }
        return ResolverPath.normalized(lhs.url) < ResolverPath.normalized(rhs.url)
    }

    private func staleDays(newest: FileItem?) -> Int? {
        guard let maxAgeDays = effectiveMaxAgeDays, let newest else { return nil }
        let age = calendar.dateComponents([.day], from: date(of: newest), to: now).day ?? 0
        return age > maxAgeDays ? age : nil
    }
}
