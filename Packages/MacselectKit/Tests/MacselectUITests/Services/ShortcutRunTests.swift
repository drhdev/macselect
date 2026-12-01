import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@Suite("Services: Shortcuts runs")
struct ShortcutRunTests {
    private func makeModel(_ collections: [BackupCollection], runner: StubRunExecutor = StubRunExecutor())
        -> AppModel
    {
        var services = ServiceContainer.preview(collections: collections)
        services.runner = runner
        return AppModel(services: services)
    }

    @Test func startsWithTheShortcutTriggerAndLoadsFirst() async throws {
        let runner = StubRunExecutor(outcome: .succeededWithWarnings)
        let model = makeModel([SampleCollections.enpass], runner: runner)
        #expect(!model.isLoaded)
        let task = try await model.startShortcutRun(for: SampleCollections.enpass.id)
        await task.value
        #expect(model.isLoaded)
        #expect(runner.receivedRequests.map(\.trigger) == [.shortcut])
        #expect(model.latestOutcome(for: SampleCollections.enpass.id) == .succeededWithWarnings)
        #expect(await model.collectionsForShortcuts().map(\.id) == [SampleCollections.enpass.id])
    }

    @Test func refusesWhatShortcutsCannotDo() async {
        var asking = SampleCollections.enpass
        asking.action.askPasswordEachRun = true
        var nowhere = SampleCollections.dotfiles
        nowhere.destinations = []
        let model = makeModel([asking, nowhere])
        await #expect(throws: AppModel.ShortcutRunRefusal.asksForPassword(collectionName: "Enpass")) {
            _ = try await model.startShortcutRun(for: asking.id)
        }
        await #expect(throws: AppModel.ShortcutRunRefusal.noDestinations(collectionName: "Dotfiles")) {
            _ = try await model.startShortcutRun(for: nowhere.id)
        }
        await #expect(throws: AppModel.ShortcutRunRefusal.collectionNotFound) {
            _ = try await model.startShortcutRun(for: CollectionID())
        }
    }

    @Test func refusesASecondRunWhileOneIsRunning() async throws {
        let model = makeModel([SampleCollections.enpass], runner: StubRunExecutor(stepDelay: .milliseconds(50)))
        let task = try await model.startShortcutRun(for: SampleCollections.enpass.id)
        await #expect(throws: AppModel.ShortcutRunRefusal.alreadyRunning(collectionName: "Enpass")) {
            _ = try await model.startShortcutRun(for: SampleCollections.enpass.id)
        }
        await task.value
    }
}
