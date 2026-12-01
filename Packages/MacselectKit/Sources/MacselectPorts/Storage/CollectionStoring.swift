import Foundation
import MacselectModel

/// Result of loading all collections. Damaged files are moved to quarantine and reported, never overwritten.
public struct CollectionLoadResult: Sendable {
    public var collections: [BackupCollection]
    public var failures: [MacselectError]

    public init(collections: [BackupCollection], failures: [MacselectError] = []) {
        self.collections = collections
        self.failures = failures
    }
}

/// Persistence of collections, one JSON file each under `AppPaths`. Implemented by A3.
public protocol CollectionStoring: Sendable {
    func loadAll() async -> CollectionLoadResult
    /// Writes atomically with `~` placeholders.
    func save(_ collection: BackupCollection) async throws(MacselectError)
    func delete(_ id: CollectionID) async throws(MacselectError)
    /// Writes a `.macselect` file without bookmark data.
    func export(_ collection: BackupCollection, to url: URL) async throws(MacselectError)
    /// Reads a `.macselect` file and assigns a new ID if the collection already exists.
    func importCollection(from url: URL) async throws(MacselectError) -> BackupCollection
}

/// Persistence of `settings.json`. Implemented by A3.
public protocol SettingsStoring: Sendable {
    /// Returns defaults when no file exists.
    func load() async throws(MacselectError) -> AppSettings
    func save(_ settings: AppSettings) async throws(MacselectError)
}

/// Run history as JSON Lines per collection, rotated. Implemented by A3.
public protocol HistoryStoring: Sendable {
    func append(_ record: RunRecord) async throws(MacselectError)
    /// Newest first.
    func records(for collection: CollectionID, limit: Int) async throws(MacselectError) -> [RunRecord]
    func lastSuccessfulRun(for collection: CollectionID) async throws(MacselectError) -> RunRecord?
    func deleteHistory(for collection: CollectionID) async throws(MacselectError)
}
