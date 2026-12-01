import Foundation
import MacselectModel
import MacselectPorts
import Observation

/// Loads the history of one collection page by page, newest first. Only the loaded page is kept in memory.
@Observable
final class HistoryModel {
    /// Number of records loaded per page.
    let pageSize: Int
    private(set) var collectionID: CollectionID?
    private(set) var records: [RunRecord] = []
    private(set) var isLoading = false
    /// Whether the store may hold more records than loaded.
    private(set) var canLoadMore = false
    private(set) var error: MacselectError?
    private var limit: Int

    init(pageSize: Int = 100) {
        self.pageSize = max(1, pageSize)
        self.limit = self.pageSize
    }

    /// Loads the first page for a collection; `nil` clears the list.
    func load(_ id: CollectionID?, from store: any HistoryStoring) async {
        if id != collectionID {
            records = []
            limit = pageSize
        }
        collectionID = id
        await reload(from: store)
    }

    /// Loads one more page.
    func loadMore(from store: any HistoryStoring) async {
        guard canLoadMore, !isLoading else { return }
        limit += pageSize
        await reload(from: store)
    }

    /// Reloads the pages loaded so far, e.g. after a run finished.
    func reload(from store: any HistoryStoring) async {
        guard let collectionID else {
            records = []
            canLoadMore = false
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await store.records(for: collectionID, limit: limit)
            // Ignore a result that arrives after the collection was switched.
            guard collectionID == self.collectionID else { return }
            records = loaded
            canLoadMore = loaded.count >= limit
            error = nil
        } catch {
            self.error = error
        }
    }

    /// The record with the given id, for the detail area.
    func record(_ id: RunID?) -> RunRecord? {
        guard let id else { return nil }
        return records.first { $0.id == id }
    }
}
