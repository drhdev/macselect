import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Run: Try Again")
struct RunRetryTests {
    private func makeModel(
        _ collections: [BackupCollection] = [SampleCollections.enpass],
        runner: StubRunExecutor = StubRunExecutor()
    ) -> AppModel {
        var services = ServiceContainer.preview(collections: collections)
        services.runner = runner
        services.history = InMemoryHistoryStore()
        let model = AppModel(services: services)
        model.replaceCollections(collections)
        return model
    }

    @Test func onlyFailuresOfferTryAgain() {
        #expect(RunRetry.offersRetry(after: .failed(.destinationUnreachable(name: "NAS"))))
        #expect(!RunRetry.offersRetry(after: .succeeded))
        #expect(!RunRetry.offersRetry(after: .succeededWithWarnings))
        #expect(!RunRetry.offersRetry(after: .cancelled))
        #expect(!RunRetry.offersRetry(after: nil))
    }

    @Test func tryAgainStartsTheSameCollectionManually() async {
        let runner = StubRunExecutor(outcome: .succeeded)
        let model = makeModel(runner: runner)
        let id = SampleCollections.enpass.id
        #expect(RunRetry(appModel: model).retry(id) == .started)
        #expect(runner.receivedRequests.map(\.collection.id) == [id])
        #expect(runner.receivedRequests.first?.trigger == .manual)
        #expect(await eventually { model.runState(for: id).progress?.outcome == .succeeded })
    }

    @Test func tryAgainUsesTheEditorWorkingCopy() {
        let runner = StubRunExecutor()
        let model = makeModel(runner: runner)
        let editor = EditorModel(sourceLocation: URL(filePath: "/Users/preview", directoryHint: .isDirectory))
        var edited = SampleCollections.enpass
        edited.tree = []
        editor.collection = edited
        model.openEditor = editor
        #expect(RunRetry(appModel: model).retry(edited.id) == .started)
        #expect(runner.receivedRequests.first?.collection.tree == [])
    }

    @Test func collectionAskingForItsPasswordGetsThePromptFirst() {
        let runner = StubRunExecutor()
        var collection = SampleCollections.enpass
        collection.action.askPasswordEachRun = true
        let model = makeModel([collection], runner: runner)
        #expect(RunRetry(appModel: model).retry(collection.id) == .needsPassword(collection))
        #expect(runner.receivedRequests.isEmpty)
    }

    @Test func nothingStartsWithoutDestinationWhileRunningOrForAMissingCollection() async throws {
        var empty = SampleCollections.dotfiles
        empty.destinations = []
        let runner = StubRunExecutor(stepDelay: .milliseconds(50))
        let model = makeModel([SampleCollections.enpass, empty], runner: runner)
        let retry = RunRetry(appModel: model)

        #expect(!retry.canRetry(empty.id))
        #expect(retry.retry(empty.id) == .unavailable)
        #expect(retry.retry(CollectionID()) == .unavailable)

        let task = try #require(model.startRun(for: SampleCollections.enpass))
        #expect(!retry.canRetry(SampleCollections.enpass.id))
        #expect(retry.retry(SampleCollections.enpass.id) == .unavailable)
        #expect(runner.receivedRequests.count == 1)
        model.cancelRun(for: SampleCollections.enpass.id)
        await task.value
        #expect(retry.canRetry(SampleCollections.enpass.id))
    }
}
