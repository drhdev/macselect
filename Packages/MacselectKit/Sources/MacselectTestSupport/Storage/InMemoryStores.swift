import Foundation
import MacselectModel
import MacselectPorts

/// Collections in memory.
public actor InMemoryCollectionStore: CollectionStoring {
    private var collections: [CollectionID: BackupCollection]
    public private(set) var exported: [URL: BackupCollection] = [:]

    public init(collections: [BackupCollection] = []) {
        self.collections = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })
    }

    public func loadAll() -> CollectionLoadResult {
        CollectionLoadResult(collections: collections.values.sorted { $0.name < $1.name })
    }

    public func save(_ collection: BackupCollection) throws(MacselectError) {
        collections[collection.id] = collection
    }

    public func delete(_ id: CollectionID) throws(MacselectError) {
        collections.removeValue(forKey: id)
    }

    public func export(_ collection: BackupCollection, to url: URL) throws(MacselectError) {
        exported[url] = collection
    }

    public func importCollection(from url: URL) throws(MacselectError) -> BackupCollection {
        guard var collection = exported[url] else { throw .readFailed(path: url.path(), detail: "not exported") }
        if collections[collection.id] != nil { collection.id = CollectionID() }
        collections[collection.id] = collection
        return collection
    }
}

/// Settings in memory.
public actor InMemorySettingsStore: SettingsStoring {
    private var settings: AppSettings

    public init(settings: AppSettings = AppSettings()) {
        self.settings = settings
    }

    public func load() throws(MacselectError) -> AppSettings { settings }

    public func save(_ settings: AppSettings) throws(MacselectError) {
        self.settings = settings
    }
}

/// History in memory, newest first.
public actor InMemoryHistoryStore: HistoryStoring {
    private var records: [CollectionID: [RunRecord]] = [:]

    public init(records: [RunRecord] = []) {
        for record in records { self.records[record.collectionID, default: []].append(record) }
    }

    public func append(_ record: RunRecord) throws(MacselectError) {
        records[record.collectionID, default: []].append(record)
    }

    public func records(for collection: CollectionID, limit: Int) throws(MacselectError) -> [RunRecord] {
        Array((records[collection] ?? []).sorted { $0.startedAt > $1.startedAt }.prefix(limit))
    }

    public func lastSuccessfulRun(for collection: CollectionID) throws(MacselectError) -> RunRecord? {
        try records(for: collection, limit: .max).first {
            $0.outcome == .succeeded || $0.outcome == .succeededWithWarnings
        }
    }

    public func deleteHistory(for collection: CollectionID) throws(MacselectError) {
        records.removeValue(forKey: collection)
    }
}
