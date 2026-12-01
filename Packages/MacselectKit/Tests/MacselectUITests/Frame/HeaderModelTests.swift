import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("HeaderModel")
struct HeaderModelTests {
    private func makeModel(_ collection: BackupCollection) -> (AppModel, StubRunExecutor) {
        let runner = StubRunExecutor()
        var services = ServiceContainer.preview(collections: [collection])
        services.runner = runner
        let model = AppModel(services: services)
        model.replaceCollections([collection])
        return (model, runner)
    }

    @Test func backUpNowStartsRunDirectly() {
        let collection = SampleCollections.enpass
        let (model, runner) = makeModel(collection)
        let header = HeaderModel()
        header.backUpNow(collection, appModel: model)
        #expect(header.passwordPromptCollection == nil)
        #expect(runner.receivedRequests.map(\.collection.id) == [collection.id])
        #expect(runner.receivedRequests.first?.trigger == .manual)
    }

    @Test func backUpNowAsksForPasswordFirst() {
        var collection = SampleCollections.enpass
        collection.action.askPasswordEachRun = true
        let (model, runner) = makeModel(collection)
        let header = HeaderModel()
        header.backUpNow(collection, appModel: model)
        #expect(header.passwordPromptCollection?.id == collection.id)
        #expect(runner.receivedRequests.isEmpty)
    }

    @Test func canBackUpNeedsDestinationAndNoRunningRun() {
        var collection = SampleCollections.enpass
        let (model, _) = makeModel(collection)
        #expect(!HeaderModel.canBackUp(nil, appModel: model))
        #expect(HeaderModel.canBackUp(collection, appModel: model))
        model.runState(for: collection.id).progress = RunProgress(
            runID: RunID(), collectionID: collection.id, phase: .copying)
        #expect(!HeaderModel.canBackUp(collection, appModel: model))
        collection.destinations = []
        #expect(!HeaderModel.canBackUp(collection, appModel: model))
    }
}
