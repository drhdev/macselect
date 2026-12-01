import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@Suite("AppModel collections")
struct AppModelCollectionsTests {
    private func makeModel(_ collections: [BackupCollection] = [SampleCollections.enpass, SampleCollections.dotfiles])
        -> (AppModel, InMemoryCollectionStore)
    {
        let store = InMemoryCollectionStore(collections: collections)
        var services = ServiceContainer.preview(collections: collections)
        services.collections = store
        let model = AppModel(services: services)
        model.replaceCollections(collections)
        model.selectedCollectionID = collections.first?.id
        return (model, store)
    }

    private func storedIDs(_ store: InMemoryCollectionStore) async -> Set<CollectionID> {
        Set(await store.loadAll().collections.map(\.id))
    }

    @Test func createAddsSelectsAndSavesWithUniqueName() async {
        let (model, store) = makeModel([])
        let first = model.createCollection(undoManager: nil)
        let second = model.createCollection(undoManager: nil)
        #expect(first.name == "New Collection")
        #expect(second.name == "New Collection 2")
        #expect(model.selectedCollectionID == second.id)
        #expect(model.runStates[second.id] != nil)
        #expect(await eventually { await storedIDs(store) == [first.id, second.id] })
    }

    @Test func deleteIsUndoableAndRedoable() async {
        let (model, store) = makeModel()
        let undo = makeUndoManager()
        let id = SampleCollections.enpass.id
        grouped(undo) { model.deleteCollection(id, undoManager: undo) }
        #expect(!model.collections.contains { $0.id == id })
        #expect(model.selectedCollectionID == SampleCollections.dotfiles.id)
        #expect(await eventually { await !storedIDs(store).contains(id) })

        undo.undo()
        #expect(model.collections.first?.id == id)
        #expect(model.selectedCollectionID == id)
        #expect(await eventually { await storedIDs(store).contains(id) })

        undo.redo()
        #expect(!model.collections.contains { $0.id == id })
        #expect(await eventually { await !storedIDs(store).contains(id) })
    }

    @Test func duplicateInsertsCopyAfterOriginal() {
        let (model, _) = makeModel()
        let undo = makeUndoManager()
        grouped(undo) { model.duplicateCollection(SampleCollections.enpass.id, undoManager: undo) }
        #expect(model.collections.count == 3)
        #expect(model.collections[1].name == "Enpass Copy")
        #expect(model.selectedCollectionID == model.collections[1].id)
        undo.undo()
        #expect(model.collections.map(\.id) == [SampleCollections.enpass.id, SampleCollections.dotfiles.id])
    }

    @Test func updateChangesEditorCopyAndUndoRestores() async {
        let (model, store) = makeModel()
        let undo = makeUndoManager()
        let editor = EditorModel(sourceLocation: URL(filePath: "/Users/preview"))
        // The editor's working copy has a tree edit the app model does not know yet.
        var working = SampleCollections.enpass
        working.tree = []
        editor.collection = working
        let id = SampleCollections.enpass.id

        grouped(undo) {
            model.updateCollection(
                id, \.destinations, to: [], actionName: "Remove", undoManager: undo, editor: editor)
        }
        #expect(editor.collection?.destinations.isEmpty == true)
        #expect(model.collections[0].destinations.isEmpty)
        #expect(model.collections[0].tree.isEmpty, "the working copy wins")
        #expect(
            await eventually {
                await store.loadAll().collections.first { $0.id == id }?.destinations.isEmpty == true
            })

        undo.undo()
        #expect(editor.collection?.destinations == SampleCollections.enpass.destinations)
        #expect(model.collections[0].destinations == SampleCollections.enpass.destinations)
        #expect(undo.canRedo)
    }

    @Test func unchangedValueRegistersNoUndo() {
        let (model, _) = makeModel()
        let undo = makeUndoManager()
        grouped(undo) {
            model.updateCollection(
                SampleCollections.enpass.id, \.name, to: "Enpass", actionName: "Rename", undoManager: undo)
        }
        #expect(undo.undoActionName.isEmpty, "no undo action was registered")
    }

    @Test func renameTrimsAndIgnoresBlankNames() {
        let (model, _) = makeModel()
        model.renameCollection(SampleCollections.enpass.id, to: "   ", undoManager: nil)
        #expect(model.collections[0].name == "Enpass")
        model.renameCollection(SampleCollections.enpass.id, to: "  Passwords  ", undoManager: nil)
        #expect(model.collections[0].name == "Passwords")
    }

    @Test func changesReachTheTriggerCoordinator() async {
        let coordinator = RecordingTriggerCoordinator()
        var services = ServiceContainer.preview(collections: [])
        services.triggers = coordinator
        let model = AppModel(services: services)
        let created = model.createCollection(undoManager: nil)
        #expect(await eventually { await coordinator.collections.map(\.id) == [created.id] })
    }

    @Test func exportAndImportGoThroughTheStore() async throws {
        let (model, store) = makeModel()
        let url = URL(filePath: "/Preview/Export/Enpass.macselect")
        await model.exportCollection(SampleCollections.enpass.id, to: url)
        #expect(await store.exported[url]?.name == "Enpass")
        await model.importCollection(from: url, undoManager: nil)
        #expect(model.collections.count == 3)
        #expect(model.selectedCollection?.name == "Enpass")
        #expect(model.selectedCollectionID != SampleCollections.enpass.id)
    }

    @Test func importedCollectionsAreAddedSelectedAndUndoneInOneStep() async {
        let (model, _) = makeModel([SampleCollections.enpass])
        let undo = makeUndoManager()
        let first = CollectionEditing.newCollection(baseName: "First", existing: model.collections)
        let second = CollectionEditing.newCollection(baseName: "Second", existing: model.collections)
        model.addImportedCollections([first, second], undoManager: undo)
        #expect(model.collections.map(\.id) == [SampleCollections.enpass.id, first.id, second.id])
        #expect(model.selectedCollectionID == second.id)

        undo.undo()
        #expect(model.collections.map(\.id) == [SampleCollections.enpass.id])
        #expect(!undo.canUndo)
    }

    @Test func importedCollectionAlreadyInTheListIsNotAddedTwice() {
        let (model, _) = makeModel([SampleCollections.enpass])
        var changed = SampleCollections.enpass
        changed.name = "Changed"
        model.addImportedCollections([changed], undoManager: nil)
        #expect(model.collections.map(\.name) == ["Changed"])
    }

    @Test func failedImportPresentsError() async {
        let (model, _) = makeModel()
        await model.importCollection(from: URL(filePath: "/missing.macselect"), undoManager: nil)
        #expect(model.presentedError != nil)
        #expect(model.collections.count == 2)
    }

    @Test func splitOrientationIsRemembered() async {
        let (model, _) = makeModel()
        let editor = EditorModel(sourceLocation: URL(filePath: "/Users/preview"))
        model.setSplitOrientation(.stacked, editor: editor)
        #expect(editor.splitOrientation == .stacked)
        #expect(model.settings.splitOrientation == .stacked)
        #expect(await eventually { (try? await model.services.settings.load().splitOrientation) == .stacked })
    }
}
