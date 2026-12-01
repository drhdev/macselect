import Foundation
import MacselectModel

/// The JSON shapes the tool writes with `--json`. Field names are stable; scripts may rely on them.
/// Passwords never appear in any report.
nonisolated enum CLIReport {
    /// A collection as listed by `macselect list`.
    struct CollectionSummary: Codable, Hashable, Sendable {
        var id: String
        var name: String
        var destinationCount: Int
        var asksForPasswordEachRun: Bool
        var lastRun: RunSummary?
    }

    /// The newest history entry of a collection.
    struct RunSummary: Codable, Hashable, Sendable {
        var outcome: String
        var trigger: String
        var startedAt: Date
        var finishedAt: Date
        var fileCount: Int
        var totalBytes: Int64
    }

    /// `macselect list`.
    struct Listing: Codable, Hashable, Sendable {
        var collections: [CollectionSummary]
        /// Collection files that could not be read.
        var problems: [Problem]
    }

    /// One entry of `macselect preview`.
    struct Entry: Codable, Hashable, Sendable {
        var targetPath: String
        var sourcePath: String
        var isDirectory: Bool
        var size: Int64
        var modifiedAt: Date?
        var status: String
        /// Days since the newest match, for `stale` entries.
        var staleDays: Int?
        var isIncluded: Bool
    }

    /// A problem attached to a tree node, e.g. a rule without matches.
    struct Issue: Codable, Hashable, Sendable {
        var path: String
        var status: String
        var staleDays: Int?
    }

    /// Two entries claiming the same place in the image.
    struct Conflict: Codable, Hashable, Sendable {
        var targetPath: String
        var suggestedName: String
    }

    /// `macselect preview`.
    struct Preview: Codable, Hashable, Sendable {
        var collection: CollectionReference
        var resolvedAt: Date
        var fileCount: Int
        var totalBytes: Int64
        var entries: [Entry]
        var issues: [Issue]
        var conflicts: [Conflict]
    }

    /// Identifies the collection a report is about.
    struct CollectionReference: Codable, Hashable, Sendable {
        var id: String
        var name: String
    }

    /// Result per destination of `macselect run`.
    struct DestinationResult: Codable, Hashable, Sendable {
        var destinationID: String
        var outcome: String
        var fileName: String?
        var bytes: Int64?
        var error: Problem?
    }

    /// `macselect run`.
    struct Run: Codable, Hashable, Sendable {
        var collection: CollectionReference
        var outcome: String
        var exitCode: Int32
        var error: Problem?
        var fileCount: Int?
        var totalBytes: Int64?
        var startedAt: Date?
        var finishedAt: Date?
        var destinations: [DestinationResult]
    }

    /// An error in words, with a hint and the exit code it leads to.
    struct Problem: Codable, Hashable, Sendable {
        var message: String
        var hint: String?
    }

    /// The document written for a failed command in `--json` mode.
    struct Failure: Codable, Hashable, Sendable {
        var error: Problem
        var exitCode: Int32
    }
}

// MARK: - Building reports from the model

nonisolated extension CLIReport {
    static func collection(_ collection: BackupCollection, lastRecord: RunRecord?) -> CollectionSummary {
        CollectionSummary(
            id: collection.id.description, name: collection.name, destinationCount: collection.destinations.count,
            asksForPasswordEachRun: collection.action.askPasswordEachRun,
            lastRun: lastRecord.map(runSummary(_:)))
    }

    static func runSummary(_ record: RunRecord) -> RunSummary {
        RunSummary(
            outcome: outcomeName(record.outcome), trigger: record.trigger.rawValue, startedAt: record.startedAt,
            finishedAt: record.finishedAt, fileCount: record.fileCount, totalBytes: record.totalBytes)
    }

    static func preview(_ resolved: ResolvedCollection, of collection: BackupCollection, home: URL) -> Preview {
        Preview(
            collection: reference(collection), resolvedAt: resolved.resolvedAt, fileCount: resolved.fileCount,
            totalBytes: resolved.totalBytes,
            entries: resolved.entries.map { entry in
                Entry(
                    targetPath: entry.targetPath,
                    sourcePath: HomeDirectoryPath.abbreviate(
                        entry.sourceURL.path(percentEncoded: false), home: home.path(percentEncoded: false)),
                    isDirectory: entry.isDirectory, size: entry.size, modifiedAt: entry.modificationDate,
                    status: statusName(entry.status), staleDays: staleDays(entry.status),
                    isIncluded: entry.status.isIncluded)
            },
            issues: resolved.issues.map {
                Issue(path: $0.path, status: statusName($0.status), staleDays: staleDays($0.status))
            },
            conflicts: resolved.conflicts.map { Conflict(targetPath: $0.targetPath, suggestedName: $0.suggestedName) })
    }

    static func reference(_ collection: BackupCollection) -> CollectionReference {
        CollectionReference(id: collection.id.description, name: collection.name)
    }

    /// Stable machine-readable name of an outcome.
    static func outcomeName(_ outcome: RunOutcome) -> String {
        switch outcome {
        case .succeeded: "succeeded"
        case .succeededWithWarnings: "succeededWithWarnings"
        case .failed: "failed"
        case .cancelled: "cancelled"
        }
    }

    /// Stable machine-readable name of an entry status.
    static func statusName(_ status: EntryStatus) -> String {
        switch status {
        case .ok: "ok"
        case .missing: "missing"
        case .noMatches: "noMatches"
        case .noAccess: "noAccess"
        case .needsFullDiskAccess: "needsFullDiskAccess"
        case .needsRoot: "needsRoot"
        case .systemProtected: "systemProtected"
        case .stale: "stale"
        case .moved: "moved"
        }
    }

    static func staleDays(_ status: EntryStatus) -> Int? {
        if case .stale(let days) = status { return days }
        return nil
    }
}
