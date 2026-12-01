import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("HistoryModel")
struct HistoryModelTests {
    private func records(_ collection: CollectionID, count: Int) -> [RunRecord] {
        (0..<count).map { index in
            let start = Date(timeIntervalSinceReferenceDate: 800_000_000 + Double(index) * 3_600)
            return RunRecord(
                id: RunID(), collectionID: collection, trigger: .manual, startedAt: start,
                finishedAt: start.addingTimeInterval(10), outcome: .succeeded, fileCount: index, totalBytes: 1,
                destinations: [], issues: [], password: PasswordStamp(ref: .default, version: 1))
        }
    }

    @Test func loadsPageByPageNewestFirst() async {
        let id = SampleCollections.enpass.id
        let all = records(id, count: 5)
        let store = InMemoryHistoryStore(records: all)
        let model = HistoryModel(pageSize: 2)
        await model.load(id, from: store)
        #expect(model.records.map(\.fileCount) == [4, 3])
        #expect(model.canLoadMore)
        await model.loadMore(from: store)
        await model.loadMore(from: store)
        #expect(model.records.count == 5)
        #expect(!model.canLoadMore)
        await model.loadMore(from: store)
        #expect(model.records.count == 5)
        #expect(model.record(all[0].id)?.fileCount == 0)
        #expect(model.record(nil) == nil)
    }

    @Test func switchingCollectionResetsPaging() async {
        let first = SampleCollections.enpass.id
        let second = SampleCollections.dotfiles.id
        let store = InMemoryHistoryStore(records: records(first, count: 4) + records(second, count: 1))
        let model = HistoryModel(pageSize: 2)
        await model.load(first, from: store)
        await model.loadMore(from: store)
        #expect(model.records.count == 4)
        await model.load(second, from: store)
        #expect(model.collectionID == second)
        #expect(model.records.count == 1)
        #expect(!model.canLoadMore)
        await model.load(nil, from: store)
        #expect(model.records.isEmpty)
    }

    @Test func reloadPicksUpNewRuns() async throws {
        let id = SampleCollections.enpass.id
        let store = InMemoryHistoryStore(records: records(id, count: 1))
        let model = HistoryModel()
        await model.load(id, from: store)
        try await store.append(records(id, count: 3)[2])
        await model.reload(from: store)
        #expect(model.records.count == 2)
        #expect(model.records.first?.fileCount == 2)
    }
}
