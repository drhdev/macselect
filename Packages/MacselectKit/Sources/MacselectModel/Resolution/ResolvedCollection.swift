import Foundation

/// The result of resolving a collection: what a run would copy right now (concept §4.4, §7.3 step 1).
public struct ResolvedCollection: Hashable, Sendable, Codable {
    public var collectionID: CollectionID
    public var resolvedAt: Date
    /// Entries in deterministic order (sorted by target path).
    public var entries: [ResolvedEntry]
    public var issues: [NodeIssue]
    public var conflicts: [PathConflict]

    public init(
        collectionID: CollectionID,
        resolvedAt: Date,
        entries: [ResolvedEntry],
        issues: [NodeIssue] = [],
        conflicts: [PathConflict] = []
    ) {
        self.collectionID = collectionID
        self.resolvedAt = resolvedAt
        self.entries = entries
        self.issues = issues
        self.conflicts = conflicts
    }

    /// Entries that end up in the image.
    public var includedEntries: [ResolvedEntry] { entries.filter { $0.status.isIncluded } }

    /// Number of files (not folders) that end up in the image.
    public var fileCount: Int { includedEntries.count { !$0.isDirectory } }

    /// Total bytes of all included files.
    public var totalBytes: Int64 { includedEntries.reduce(0) { $0 + $1.size } }

    /// Whether any entry needs the privileged helper.
    public var needsRoot: Bool { entries.contains { $0.status == .needsRoot } }
}
