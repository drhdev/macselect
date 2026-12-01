import Foundation
import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectStore

@Suite("FileHistoryStore")
struct FileHistoryStoreTests {
    let environment = StoreTestEnvironment()
    let collection = CollectionID()

    @Test func recordsComeBackNewestFirstAndLimited() async throws {
        let store = environment.historyStore()
        let records = (0..<5).map { StoreTestEnvironment.record(collection, startedAt: Double($0) * 60) }
        for record in records.shuffled() { try await store.append(record) }

        #expect(try await store.records(for: collection, limit: 10) == records.reversed())
        #expect(try await store.records(for: collection, limit: 2) == Array(records.reversed().prefix(2)))
        #expect(try await store.records(for: collection, limit: 0).isEmpty)
    }

    @Test func eachRecordIsOneLineInItsCollectionFile() async throws {
        let store = environment.historyStore()
        let other = CollectionID()
        try await store.append(StoreTestEnvironment.record(collection, startedAt: 0))
        try await store.append(
            StoreTestEnvironment.record(collection, startedAt: 1, outcome: .failed(.passwordMissing)))
        try await store.append(StoreTestEnvironment.record(other, startedAt: 2))

        let text = try #require(await environment.text(at: environment.paths.historyFile(for: collection)))
        #expect(text.split(separator: "\n").count == 2)
        #expect(text.hasSuffix("\n"))
        #expect(try await store.records(for: other, limit: 10).count == 1)
        #expect(await environment.fileSystem.ownerOnly(at: environment.paths.historyFile(for: collection)) == true)
        #expect(await environment.fileSystem.ownerOnly(at: environment.paths.historyDirectory) == true)
    }

    @Test func historyOfAnUnknownCollectionIsEmpty() async throws {
        let store = environment.historyStore()
        #expect(try await store.records(for: collection, limit: 10).isEmpty)
        #expect(try await store.lastSuccessfulRun(for: collection) == nil)
    }

    @Test func lastSuccessfulRunSkipsFailuresAndCountsWarnings() async throws {
        let store = environment.historyStore()
        let warning = StoreTestEnvironment.record(collection, startedAt: 10, outcome: .succeededWithWarnings)
        try await store.append(StoreTestEnvironment.record(collection, startedAt: 0))
        try await store.append(warning)
        try await store.append(StoreTestEnvironment.record(collection, startedAt: 20, outcome: .cancelled))
        try await store.append(
            StoreTestEnvironment.record(collection, startedAt: 30, outcome: .failed(.volumeNotFound(name: "Stick"))))

        #expect(try await store.lastSuccessfulRun(for: collection) == warning)
    }

    @Test func onlyFailuresMeanNoSuccessfulRun() async throws {
        let store = environment.historyStore()
        try await store.append(StoreTestEnvironment.record(collection, startedAt: 0, outcome: .cancelled))
        #expect(try await store.lastSuccessfulRun(for: collection) == nil)
    }

    @Test func rotationKeepsTheConfiguredGenerations() async throws {
        let lineSize = try StoreCoding.lineEncoder().encode(StoreTestEnvironment.record(collection, startedAt: 0))
            .count
        // Room for two records per file, two rotated files: at most six records survive.
        let store = environment.historyStore(maximumFileSize: Int64(lineSize * 2 + 10), archivedGenerations: 2)
        let records = (0..<9).map { StoreTestEnvironment.record(collection, startedAt: Double($0)) }
        for record in records { try await store.append(record) }

        let files = await environment.paths(below: environment.paths.historyDirectory)
        #expect(
            files == [
                environment.paths.historyDirectory.path() + "\(collection).1.jsonl",
                environment.paths.historyDirectory.path() + "\(collection).2.jsonl",
                environment.paths.historyDirectory.path() + "\(collection).jsonl",
            ])
        let kept = try await store.records(for: collection, limit: 100)
        #expect(kept == Array(records.reversed().prefix(5)))
        #expect(try await store.records(for: collection, limit: 2) == Array(records.reversed().prefix(2)))
    }

    @Test func rotationWithoutArchivesDropsOldRecords() async throws {
        let lineSize = try StoreCoding.lineEncoder().encode(StoreTestEnvironment.record(collection, startedAt: 0))
            .count
        let store = environment.historyStore(maximumFileSize: Int64(lineSize + 10), archivedGenerations: 0)
        for offset in 0..<3 {
            try await store.append(StoreTestEnvironment.record(collection, startedAt: Double(offset)))
        }

        let kept = try await store.records(for: collection, limit: 100)
        #expect(kept.count == 1)
        #expect(kept.first?.startedAt == StoreTestEnvironment.fixedNow.addingTimeInterval(2))
    }

    @Test func lastSuccessfulRunIsFoundInRotatedFiles() async throws {
        let lineSize = try StoreCoding.lineEncoder().encode(StoreTestEnvironment.record(collection, startedAt: 0))
            .count
        let store = environment.historyStore(maximumFileSize: Int64(lineSize + 10), archivedGenerations: 2)
        let success = StoreTestEnvironment.record(collection, startedAt: 0)
        try await store.append(success)
        try await store.append(StoreTestEnvironment.record(collection, startedAt: 1, outcome: .cancelled))

        #expect(try await store.lastSuccessfulRun(for: collection) == success)
    }

    @Test func damagedLinesAreSkipped() async throws {
        let store = environment.historyStore()
        let good = StoreTestEnvironment.record(collection, startedAt: 0)
        try await store.append(good)
        try await environment.fileSystem.memory.appendLine(
            Data("{\"truncated\": tr".utf8), to: environment.paths.historyFile(for: collection))
        let later = StoreTestEnvironment.record(collection, startedAt: 5)
        try await store.append(later)

        #expect(try await store.records(for: collection, limit: 10) == [later, good])
    }

    @Test func deleteHistoryRemovesAllGenerations() async throws {
        let lineSize = try StoreCoding.lineEncoder().encode(StoreTestEnvironment.record(collection, startedAt: 0))
            .count
        let store = environment.historyStore(maximumFileSize: Int64(lineSize + 10), archivedGenerations: 2)
        let other = CollectionID()
        for offset in 0..<4 {
            try await store.append(StoreTestEnvironment.record(collection, startedAt: Double(offset)))
        }
        try await store.append(StoreTestEnvironment.record(other, startedAt: 0))

        try await store.deleteHistory(for: collection)

        #expect(
            await environment.paths(below: environment.paths.historyDirectory) == [
                environment.paths.historyFile(for: other).path()
            ])
        #expect(try await store.records(for: collection, limit: 10).isEmpty)
    }

    @Test func datesRoundTripWithFractionalSeconds() async throws {
        let store = environment.historyStore()
        var record = StoreTestEnvironment.record(collection, startedAt: 0.25)
        record.finishedAt = record.startedAt.addingTimeInterval(1.5)
        try await store.append(record)

        #expect(try await store.records(for: collection, limit: 1) == [record])
    }
}
