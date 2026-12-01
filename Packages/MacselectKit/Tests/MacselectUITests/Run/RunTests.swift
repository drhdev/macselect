import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("AppModel runs")
struct RunTests {
    private func record(_ collection: CollectionID, outcome: RunOutcome, minutesAgo: Double) -> RunRecord {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000 - minutesAgo * 60)
        return RunRecord(
            id: RunID(), collectionID: collection, trigger: .manual, startedAt: start,
            finishedAt: start.addingTimeInterval(30), outcome: outcome, fileCount: 3, totalBytes: 1_000,
            destinations: [], issues: [], password: PasswordStamp(ref: .default, version: 1))
    }

    private func makeModel(
        runner: StubRunExecutor = StubRunExecutor(), history: InMemoryHistoryStore = InMemoryHistoryStore()
    ) -> AppModel {
        var services = ServiceContainer.preview(collections: [SampleCollections.enpass])
        services.runner = runner
        services.history = history
        let model = AppModel(services: services)
        model.replaceCollections([SampleCollections.enpass])
        return model
    }

    @Test func runReachesItsOutcomeAndRefreshesTheLastRecord() async throws {
        let id = SampleCollections.enpass.id
        let latest = record(id, outcome: .succeeded, minutesAgo: 1)
        let history = InMemoryHistoryStore(records: [record(id, outcome: .cancelled, minutesAgo: 60), latest])
        let model = makeModel(history: history)
        let task = try #require(model.startRun(for: SampleCollections.enpass))
        await task.value
        let state = model.runState(for: id)
        #expect(state.progress?.outcome == .succeeded)
        #expect(!state.isRunning)
        #expect(state.lastRecord?.id == latest.id)
    }

    @Test func secondStartWhileRunningIsIgnored() async throws {
        let runner = StubRunExecutor(stepDelay: .milliseconds(50))
        let model = makeModel(runner: runner)
        let task = try #require(model.startRun(for: SampleCollections.enpass))
        #expect(model.startRun(for: SampleCollections.enpass) == nil)
        #expect(runner.receivedRequests.count == 1)
        model.cancelRun(for: SampleCollections.enpass.id)
        await task.value
        #expect(model.runState(for: SampleCollections.enpass.id).progress?.outcome == .cancelled)
    }

    @Test func triggerIsPassedToTheExecutor() async throws {
        let runner = StubRunExecutor()
        let model = makeModel(runner: runner)
        let task = try #require(
            model.startRun(for: SampleCollections.enpass, trigger: .schedule, password: SecretData("secret")))
        await task.value
        #expect(runner.receivedRequests.first?.trigger == .schedule)
    }

    @Test func dismissClearsFinishedResult() async throws {
        let model = makeModel()
        let task = try #require(model.startRun(for: SampleCollections.enpass))
        await task.value
        model.dismissRunResult(for: SampleCollections.enpass.id)
        #expect(model.runState(for: SampleCollections.enpass.id).progress == nil)
    }

    @Test func missingLastRecordsAreLoaded() async {
        let id = SampleCollections.enpass.id
        let only = record(id, outcome: .succeededWithWarnings, minutesAgo: 5)
        let model = makeModel(history: InMemoryHistoryStore(records: [only]))
        await model.refreshMissingLastRecords()
        #expect(model.runState(for: id).lastRecord?.id == only.id)
    }

    @Test func remainingTimeIsRoundedUpToFiveSeconds() {
        #expect(RunText.remaining(nil) == nil)
        #expect(RunText.remaining(.zero) == nil)
        #expect(RunText.remaining(.seconds(1)) == RunText.remaining(.seconds(5)))
        #expect(RunText.remaining(.seconds(6)) == RunText.remaining(.seconds(10)))
        #expect(RunText.remaining(.milliseconds(5_500)) == RunText.remaining(.seconds(10)))
    }
}
