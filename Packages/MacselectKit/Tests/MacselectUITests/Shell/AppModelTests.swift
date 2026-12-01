import MacselectModel
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("AppModel")
struct AppModelTests {
    @Test func loadReadsCollectionsAndSelectsFirst() async {
        let model = AppModel(services: .preview(collections: [SampleCollections.enpass, SampleCollections.dotfiles]))
        await model.load()
        #expect(model.isLoaded)
        #expect(model.collections.count == 2)
        #expect(model.selectedCollectionID != nil)
        #expect(model.runStates.count == 2)
    }

    @Test func replacingCollectionsDropsStaleStateAndSelection() {
        let model = AppModel(services: .preview(collections: []))
        model.replaceCollections([SampleCollections.enpass, SampleCollections.dotfiles])
        model.selectedCollectionID = SampleCollections.dotfiles.id
        model.replaceCollections([SampleCollections.enpass])
        #expect(Set(model.runStates.keys) == [SampleCollections.enpass.id])
        #expect(model.selectedCollectionID == SampleCollections.enpass.id)
    }
}
