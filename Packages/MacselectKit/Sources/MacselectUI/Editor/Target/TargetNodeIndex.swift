import Foundation
import MacselectModel

/// What the latest resolution says about one node: status, size, rule result and conflicts.
nonisolated struct TargetNodeSummary: Hashable, Sendable {
    /// Most severe status of the node's entries and issues; `nil` when not resolved yet or for folders.
    var status: EntryStatus?
    /// Path the status refers to, abbreviated with `~`.
    var issuePath: String?
    var fileCount = 0
    var totalBytes: Int64 = 0
    var latestModification: Date?
    /// The source URL the resolver found (it may differ from the stored path after a move).
    var sourceURL: URL?
    /// Where the bookmark found a moved item, abbreviated with `~`; set even when another status is more
    /// severe, so "Moved – accept?" stays available (concept §7.4).
    var movedPath: String?
    var isDirectory = false
    /// Names of the files a rule currently selects, in resolver order.
    var resultNames: [String] = []
    var conflict: PathConflict?

    static let empty = TargetNodeSummary()

    /// The new location to accept for a moved item.
    var acceptableMove: URL? { movedPath == nil ? nil : sourceURL }
}

/// Lookup from node to summary, computed once per resolution so rows never search the entries themselves
/// (CLAUDE.md 3a: no expensive work in `body`).
nonisolated struct TargetNodeIndex: Hashable, Sendable {
    private var summaries: [NodeID: TargetNodeSummary] = [:]
    /// Files that end up in the image.
    private(set) var fileCount = 0
    private(set) var totalBytes: Int64 = 0
    /// Issues that are warnings plus conflicts.
    private(set) var warningCount = 0
    private(set) var isResolved = false

    init() {}

    /// - Parameters:
    ///   - resolved: the latest resolution, if any.
    ///   - treeConflicts: conflicts found directly in the tree, shown before the resolution finishes.
    init(resolved: ResolvedCollection?, treeConflicts: [PathConflict] = []) {
        var conflicts: [String: PathConflict] = [:]
        for conflict in treeConflicts + (resolved?.conflicts ?? []) where conflicts[conflict.targetPath] == nil {
            conflicts[conflict.targetPath] = conflict
        }
        for conflict in conflicts.values {
            for id in conflict.nodeIDs { summaries[id, default: .empty].conflict = conflict }
        }
        warningCount = conflicts.count
        guard let resolved else { return }
        isResolved = true
        fileCount = resolved.fileCount
        totalBytes = resolved.totalBytes

        for entry in resolved.entries {
            var summary = summaries[entry.nodeID] ?? .empty
            if summary.sourceURL == nil {
                summary.sourceURL = entry.sourceURL
                summary.isDirectory = entry.isDirectory
            }
            if entry.status.isIncluded {
                if !entry.isDirectory {
                    summary.fileCount += 1
                    summary.totalBytes += entry.size
                    summary.resultNames.append((entry.targetPath as NSString).lastPathComponent)
                }
                if let date = entry.modificationDate, date > (summary.latestModification ?? .distantPast) {
                    summary.latestModification = date
                }
            }
            summary.status = Self.moreSevere(summary.status, entry.status)
            summaries[entry.nodeID] = summary
        }
        for issue in resolved.issues {
            var summary = summaries[issue.nodeID] ?? .empty
            let status = Self.moreSevere(summary.status, issue.status)
            if status == issue.status { summary.issuePath = issue.path }
            if issue.status == .moved { summary.movedPath = issue.path }
            summary.status = status
            summaries[issue.nodeID] = summary
            if issue.status.isWarning { warningCount += 1 }
        }
    }

    subscript(id: NodeID) -> TargetNodeSummary {
        summaries[id] ?? .empty
    }

    /// The status with the higher severity; ties keep the first.
    static func moreSevere(_ current: EntryStatus?, _ candidate: EntryStatus) -> EntryStatus {
        guard let current else { return candidate }
        return severity(candidate) > severity(current) ? candidate : current
    }

    private static func severity(_ status: EntryStatus) -> Int {
        switch status {
        case .ok: 0
        case .needsRoot, .moved: 1
        case .stale, .noMatches: 2
        case .missing, .noAccess, .needsFullDiskAccess, .systemProtected: 3
        }
    }
}
