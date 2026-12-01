import Foundation
import MacselectModel
import MacselectPorts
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

    @Test func concurrentLoadsReadTheStoresOnce() async {
        let store = CountingCollectionStore(collections: [SampleCollections.enpass])
        var services = ServiceContainer.preview(collections: [])
        services.collections = store
        let model = AppModel(services: services)
        async let first: Void = model.load()
        async let second: Void = model.load()
        _ = await (first, second)
        await model.load()
        #expect(await store.loadCount == 1)
        #expect(model.collections.map(\.id) == [SampleCollections.enpass.id])
    }

    @Test func laterLoadKeepsCollectionsAddedAfterTheFirstLoad() async {
        let model = AppModel(services: .preview(collections: [SampleCollections.enpass]))
        await model.load()
        model.replaceCollections(model.collections + [SampleCollections.dotfiles])
        await model.load()
        #expect(model.collections.count == 2)
    }
}

/// Counts how often the collections are read.
private actor CountingCollectionStore: CollectionStoring {
    private let base: InMemoryCollectionStore
    private(set) var loadCount = 0

    init(collections: [BackupCollection]) {
        base = InMemoryCollectionStore(collections: collections)
    }

    func loadAll() async -> CollectionLoadResult {
        loadCount += 1
        await Task.yield()
        return await base.loadAll()
    }

    func save(_ collection: BackupCollection) async throws(MacselectError) { try await base.save(collection) }
    func delete(_ id: CollectionID) async throws(MacselectError) { try await base.delete(id) }
    func export(_ collection: BackupCollection, to url: URL) async throws(MacselectError) {
        try await base.export(collection, to: url)
    }
    func importCollection(from url: URL) async throws(MacselectError) -> BackupCollection {
        try await base.importCollection(from: url)
    }
}
