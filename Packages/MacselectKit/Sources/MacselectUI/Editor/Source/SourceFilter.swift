import Darwin
import Foundation
import MacselectModel
import MacselectPorts

/// The filter of the source browser's filter bar (concept §6.0): a name pattern plus which matches count.
/// It shows live what a rule would match today and turns into exactly that rule.
nonisolated struct SourceFilter: Hashable, Sendable {
    /// Which of the matching files are highlighted, mirroring `Rule.Selection`.
    enum Scope: String, Hashable, Sendable, CaseIterable, Identifiable {
        case all
        case newest
        case modifiedWithin

        var id: Self { self }
    }

    /// Text from the filter field. Glob characters (`*`, `?`, `[`) make it a pattern; plain text means
    /// "name contains".
    var text: String
    var scope: Scope = .all
    /// `n` for "only the newest n".
    var newestCount = 1
    /// `X` for "modified in the last X days".
    var days = 30

    /// Whether the filter restricts anything.
    var isActive: Bool { !trimmedText.isEmpty }

    private var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The glob pattern the filter and the resulting rule use.
    var pattern: String? {
        let value = trimmedText
        guard !value.isEmpty else { return nil }
        if value.contains(where: { "*?[".contains($0) }) { return value }
        return "*\(value)*"
    }

    /// The rule selection for the current scope.
    var selection: Rule.Selection {
        switch scope {
        case .all: .all
        case .newest: .newest(max(1, newestCount))
        case .modifiedWithin: .modifiedWithin(days: max(1, days))
        }
    }

    /// The files of one folder the filter matches, newest first for `newest`.
    /// Folders are never matched; packages count as files, as in the browser.
    /// - Parameters:
    ///   - items: the entries of the visible folder.
    ///   - now: reference date for "modified within".
    /// - Returns: the matching entries; empty when the filter is not active.
    func matches(in items: [FileItem], now: Date) -> [FileItem] {
        guard let pattern else { return [] }
        let candidates = items.filter { (!$0.isDirectory || $0.isPackage) && Self.glob(pattern, matches: $0.name) }
        switch selection {
        case .all:
            return candidates
        case .newest(let count):
            let sorted = candidates.sorted {
                ($0.modificationDate ?? .distantPast) > ($1.modificationDate ?? .distantPast)
            }
            return Array(sorted.prefix(count))
        case .modifiedWithin(let days):
            let limit = now.addingTimeInterval(-Double(days) * 86_400)
            return candidates.filter { ($0.modificationDate ?? .distantPast) >= limit }
        }
    }

    /// Glob matching with `fnmatch(3)`, case-sensitive like APFS defaults and rule patterns.
    static func glob(_ pattern: String, matches name: String) -> Bool {
        fnmatch(pattern, name, 0) == 0
    }
}
