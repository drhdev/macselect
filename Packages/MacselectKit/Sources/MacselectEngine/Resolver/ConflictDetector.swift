import Foundation
import MacselectModel

/// Finds target paths claimed more than once (concept §6.0) and keeps exactly one entry per path.
///
/// Target paths are compared ignoring case, because images use case-insensitive file systems.
/// The first entry in tree order wins; later ones are dropped from the entries and reported as a
/// `PathConflict` with a suggestion such as `config (ssh)`. Two folders at the same place merge;
/// only their clashing files are conflicts.
enum ConflictDetector {
    struct Result {
        var entries: [ResolvedEntry]
        var conflicts: [PathConflict]
    }

    /// - Parameter entries: entries in tree order.
    /// - Returns: one entry per target path, plus the conflicts found.
    static func deduplicate(_ entries: [ResolvedEntry]) -> Result {
        var firstIndex: [String: Int] = [:]
        var kept: [ResolvedEntry] = []
        var duplicates: [String: [ResolvedEntry]] = [:]
        var conflictOrder: [String] = []
        for entry in entries {
            let key = entry.targetPath.lowercased()
            guard let index = firstIndex[key] else {
                firstIndex[key] = kept.count
                kept.append(entry)
                continue
            }
            if kept[index].isDirectory && entry.isDirectory { continue }
            if duplicates[key] == nil { conflictOrder.append(key) }
            duplicates[key, default: []].append(entry)
        }
        let conflicts = conflictOrder.compactMap { key -> PathConflict? in
            guard let index = firstIndex[key], let others = duplicates[key], let firstOther = others.first else {
                return nil
            }
            let winner = kept[index]
            var nodeIDs: [NodeID] = []
            for nodeID in [winner.nodeID] + others.map(\.nodeID) where !nodeIDs.contains(nodeID) {
                nodeIDs.append(nodeID)
            }
            return PathConflict(
                targetPath: winner.targetPath, nodeIDs: nodeIDs, suggestedName: suggestedName(for: firstOther))
        }
        return Result(entries: kept, conflicts: conflicts)
    }

    /// The name with the source's parent folder in parentheses, e.g. `config (ssh)` for `~/.ssh/config`.
    static func suggestedName(for entry: ResolvedEntry) -> String {
        let name = ResolverPath.lastComponent(of: entry.targetPath)
        var hint = entry.sourceURL.deletingLastPathComponent().lastPathComponent
        while hint.hasPrefix(".") { hint.removeFirst() }
        if hint.isEmpty || hint == "/" { hint = "2" }
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "\(name) (\(hint))" }
        return "\(name[..<dot]) (\(hint))\(name[dot...])"
    }
}
