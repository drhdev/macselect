import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Collection options editor")
struct CollectionOptionsEditorTests {
    private struct Fixture {
        let model: AppModel
        let store: InMemoryCollectionStore
        let editor: EditorModel
        let undo: UndoManager
        let options: CollectionOptionsEditor
        let id: CollectionID

        var current: BackupCollection? { model.collections.first { $0.id == id } }

        func stored() async -> BackupCollection? {
            await store.loadAll().collections.first { $0.id == id }
        }
    }

    private func makeFixture() -> Fixture {
        let collection = SampleCollections.enpass
        let store = InMemoryCollectionStore(collections: [collection])
        var services = ServiceContainer.preview(collections: [collection])
        services.collections = store
        let model = AppModel(services: services)
        model.replaceCollections([collection])
        let editor = EditorModel(sourceLocation: services.paths.userHome)
        editor.collection = collection
        let undo = makeUndoManager()
        let options = CollectionOptionsEditor(
            collectionID: collection.id, appModel: model, editor: editor, undoManager: undo)
        return Fixture(model: model, store: store, editor: editor, undo: undo, options: options, id: collection.id)
    }

    @Test func modeChangeIsSavedAndUndoable() async {
        let fixture = makeFixture()
        grouped(fixture.undo) { fixture.options.setMode(.continuousSparsebundle) }
        #expect(fixture.current?.action.mode == .continuousSparsebundle)
        #expect(fixture.editor.collection?.action.mode == .continuousSparsebundle)
        #expect(await eventually { await fixture.stored()?.action.mode == .continuousSparsebundle })
        #expect(fixture.undo.undoActionName == "Change Image Type")

        fixture.undo.undo()
        #expect(fixture.current?.action.mode == .newImageEachRun)
        #expect(fixture.editor.collection?.action.mode == .newImageEachRun)
        #expect(await eventually { await fixture.stored()?.action.mode == .newImageEachRun })

        fixture.undo.redo()
        #expect(fixture.current?.action.mode == .continuousSparsebundle)
    }

    @Test func fullImageIntervalIsClampedAndUndoable() {
        let fixture = makeFixture()
        grouped(fixture.undo) { fixture.options.setFullImageEveryWeeks(200) }
        #expect(fixture.current?.action.fullImageEveryWeeks == CollectionOptions.fullImageWeeksRange.upperBound)
        grouped(fixture.undo) { fixture.options.setFullImageEveryWeeks(nil) }
        #expect(fixture.current?.action.fullImageEveryWeeks == nil)
        fixture.undo.undo()
        #expect(fixture.current?.action.fullImageEveryWeeks == CollectionOptions.fullImageWeeksRange.upperBound)
    }

    @Test func fileNameTemplateIsTrimmedAndBlankIgnored() {
        let fixture = makeFixture()
        grouped(fixture.undo) { fixture.options.setFileNameTemplate("  {collection}_{counter}.dmg ") }
        #expect(fixture.current?.action.fileNameTemplate == "{collection}_{counter}.dmg")
        // Outside an undo group: registering an undo step here would raise, so this also proves none is made.
        fixture.options.setFileNameTemplate("   ")
        #expect(fixture.current?.action.fileNameTemplate == "{collection}_{counter}.dmg")
        fixture.undo.undo()
        #expect(fixture.current?.action.fileNameTemplate == SampleCollections.enpass.action.fileNameTemplate)
    }

    @Test func compressionAndVerificationAreSeparateUndoSteps() {
        let fixture = makeFixture()
        grouped(fixture.undo) { fixture.options.setCompression(.off) }
        grouped(fixture.undo) { fixture.options.setVerification(.quick) }
        #expect(fixture.current?.action.compression == .off)
        #expect(fixture.current?.action.verification == .quick)
        #expect(fixture.undo.undoActionName == "Change Verification")

        fixture.undo.undo()
        #expect(fixture.current?.action.verification == SampleCollections.enpass.action.verification)
        #expect(fixture.current?.action.compression == .off)
        #expect(fixture.undo.undoActionName == "Change Compression")
        fixture.undo.undo()
        #expect(fixture.current?.action.compression == SampleCollections.enpass.action.compression)
    }

    @Test func rootDropChangeIsUndoable() async {
        let fixture = makeFixture()
        let original = SampleCollections.enpass.layout.rootDrop
        let other: MacselectModel.Layout.RootDrop = original == .flat ? .originalPath : .flat
        grouped(fixture.undo) { fixture.options.setRootDrop(other) }
        #expect(fixture.editor.collection?.layout.rootDrop == other)
        #expect(await eventually { await fixture.stored()?.layout.rootDrop == other })
        fixture.undo.undo()
        #expect(fixture.current?.layout.rootDrop == original)
    }

    @Test func unchangedValueRegistersNoUndo() {
        let fixture = makeFixture()
        // Outside an undo group: registering an undo step here would raise.
        fixture.options.setMode(SampleCollections.enpass.action.mode)
        #expect(!fixture.undo.canUndo)
        #expect(fixture.current == SampleCollections.enpass)
    }

    @Test func driveSubfolderChangeGoesThroughDestinations() {
        let fixture = makeFixture()
        let drive = Destination(
            kind: .removableVolume(volumeUUID: "A1B2", subfolder: "macselect", ejectAfterRun: false))
        grouped(fixture.undo) {
            fixture.model.updateCollection(
                fixture.id, \.destinations, to: [drive], actionName: "Add Destination", undoManager: fixture.undo,
                editor: fixture.editor)
        }
        let changed = CollectionOptions.settingSubfolder("Backups", of: drive)
        grouped(fixture.undo) {
            fixture.model.updateCollection(
                fixture.id, \.destinations, to: [changed], actionName: "Change Destination",
                undoManager: fixture.undo, editor: fixture.editor)
        }
        #expect(fixture.current?.destinations.first?.kind == changed.kind)
        fixture.undo.undo()
        #expect(fixture.current?.destinations.first?.kind == drive.kind)
    }
}
