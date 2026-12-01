import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Menu bar")
struct MenuBarTests {
    private func record(_ outcome: RunOutcome, for collection: BackupCollection) -> RunRecord {
        RunRecord(
            id: RunID(), collectionID: collection.id, trigger: .manual, startedAt: .now, finishedAt: .now,
            outcome: outcome, fileCount: 1, totalBytes: 1, destinations: [], issues: [],
            password: PasswordStamp(ref: .default, version: 1))
    }

    @Test func overallLevelPrefersRunningThenErrorThenWarning() {
        let finishedOK = MenuBarStatus.finished(.succeeded, at: .now)
        let warning = MenuBarStatus.finished(.succeededWithWarnings, at: .now)
        let failed = MenuBarStatus.finished(.failed(.passwordMissing), at: .now)
        #expect(MenuBarStatus.overallLevel(of: []) == nil)
        #expect(MenuBarStatus.overallLevel(of: [.neverBackedUp]) == nil)
        #expect(MenuBarStatus.overallLevel(of: [finishedOK, .neverBackedUp]) == .ok)
        #expect(MenuBarStatus.overallLevel(of: [finishedOK, warning]) == .warning)
        #expect(MenuBarStatus.overallLevel(of: [warning, failed, finishedOK]) == .error)
        #expect(MenuBarStatus.overallLevel(of: [failed, .running(fraction: 0.5)]) == .running)
        #expect(MenuBarStatus.symbolName(for: .error) != MenuBarStatus.symbolName(for: .ok))
    }

    @Test func statusFollowsTheRunState() {
        let collection = SampleCollections.enpass
        let state = RunState(collectionID: collection.id)
        #expect(MenuBarStatus(runState: state) == .neverBackedUp)
        state.progress = RunProgress(
            runID: RunID(), collectionID: collection.id, phase: .copying, completedBytes: 1, totalBytes: 4)
        #expect(MenuBarStatus(runState: state) == .running(fraction: 0.25))
        state.progress = nil
        let finished = record(.succeeded, for: collection)
        state.lastRecord = finished
        #expect(MenuBarStatus(runState: state) == .finished(.succeeded, at: finished.finishedAt))
    }

    @Test func launcherRunsThroughTheRunnerAndRecordsTheResult() async throws {
        let runner = StubRunExecutor()
        // The real executor appends the record; the stub does not, so the history already holds it.
        let history = InMemoryHistoryStore()
        try await history.append(record(.succeeded, for: SampleCollections.enpass))
        var services = ServiceContainer.preview(collections: [])
        services.runner = runner
        services.history = history
        let appModel = AppModel(services: services)
        appModel.replaceCollections([SampleCollections.enpass])
        let launcher = CollectionRunLauncher(appModel: appModel)

        let task = launcher.start(SampleCollections.enpass, trigger: .menuBar)
        await task?.value

        let state = appModel.runState(for: SampleCollections.enpass.id)
        #expect(!state.isRunning)
        #expect(state.lastRecord?.outcome == .succeeded)
        #expect(runner.receivedRequests.map(\.trigger) == [.menuBar])
    }

    @Test func launcherSkipsCollectionsThatNeedAPrompt() {
        var asking = SampleCollections.enpass
        asking.action.askPasswordEachRun = true
        var noDestination = SampleCollections.dotfiles
        noDestination.destinations = []
        let appModel = AppModel(services: .preview(collections: []))
        appModel.replaceCollections([asking, noDestination, SampleCollections.large(itemCount: 1)])
        let launcher = CollectionRunLauncher(appModel: appModel)
        #expect(!launcher.canStartUnattended(asking))
        #expect(!launcher.canStartUnattended(noDestination))
        #expect(launcher.startAll() == 1)
    }

    @Test func lastRecordsAreLoadedFromHistory() async throws {
        let history = InMemoryHistoryStore()
        let collection = SampleCollections.enpass
        let stored = record(.succeededWithWarnings, for: collection)
        try await history.append(stored)
        var services = ServiceContainer.preview(collections: [])
        services.history = history
        let appModel = AppModel(services: services)
        appModel.replaceCollections([collection])
        await CollectionRunLauncher(appModel: appModel).refreshLastRecords()
        #expect(appModel.runState(for: collection.id).lastRecord == stored)
    }
}
