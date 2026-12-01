import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@Suite("Services: adding files from outside the window")
struct ExternalSourceTests {
    private static let home = URL(filePath: "/Users/preview", directoryHint: .isDirectory)

    private func makeModel(_ collections: [BackupCollection]) -> (AppModel, InMemoryCollectionStore) {
        let store = InMemoryCollectionStore(collections: collections)
        var services = ServiceContainer.preview(collections: collections)
        services.collections = store
        let model = AppModel(services: services)
        model.replaceCollections(collections)
        return (model, store)
    }

    private func url(_ path: String) -> URL {
        URL(filePath: path)
    }

    private func itemPaths(_ tree: [TreeNode]) -> [String] {
        tree.compactMap { node in
            if case .item(let item) = node { return item.source.path }
            return nil
        }
    }

    // MARK: Choice

    @Test func choiceAsksOnlyWhenThereAreSeveralCollections() {
        let enpass = SampleCollections.enpass
        let dotfiles = SampleCollections.dotfiles
        #expect(CollectionChoice.make(collections: [], selectedID: nil) == .noCollections)
        #expect(CollectionChoice.make(collections: [enpass], selectedID: nil) == .only(enpass.id))
        #expect(
            CollectionChoice.make(collections: [enpass, dotfiles], selectedID: enpass.id)
                == .ask(options: [
                    .init(id: dotfiles.id, name: "Dotfiles", isSelected: false),
                    .init(id: enpass.id, name: "Enpass", isSelected: true),
                ]))
    }

    // MARK: Adder

    @Test func addsItemsAtTheRootAndSkipsDuplicates() async {
        let (model, store) = makeModel([SampleCollections.enpass])
        let id = SampleCollections.enpass.id
        let result = await CollectionSourceAdder(appModel: model).add(
            [
                url("/Users/preview/.ssh/config"),
                url("/Users/preview/Library/Preferences/in.sinew.Enpass-Desktop.plist"),
                url("/Users/preview/.ssh/config"),
                URL(string: "https://example.com/file")!,
            ], to: id)
        #expect(result == CollectionSourceAdder.Result(addedCount: 1, skippedCount: 3))
        let tree = model.collections[0].tree
        #expect(itemPaths(tree).last == "~/.ssh/config")
        #expect(tree.count == SampleCollections.enpass.tree.count + 1)
        #expect(
            await eventually {
                await store.loadAll().collections.first { $0.id == id }?.tree == tree
            })
    }

    @Test func addingGoesIntoTheOpenEditorAndCanBeUndone() async {
        let (model, _) = makeModel([SampleCollections.enpass])
        let editor = EditorModel(sourceLocation: Self.home)
        var working = SampleCollections.enpass
        working.tree = []
        editor.collection = working
        let undo = makeUndoManager()
        undo.beginUndoGrouping()
        await CollectionSourceAdder(appModel: model).add(
            [url("/Users/preview/.zshrc")], to: working.id, editor: editor, undoManager: undo)
        undo.endUndoGrouping()
        #expect(itemPaths(editor.collection?.tree ?? []) == ["~/.zshrc"], "the working copy wins")
        #expect(itemPaths(model.collections[0].tree) == ["~/.zshrc"])
        undo.undo()
        #expect(editor.collection?.tree.isEmpty == true)
    }

    @Test func unknownCollectionAddsNothing() async {
        let (model, _) = makeModel([SampleCollections.enpass])
        let result = await CollectionSourceAdder(appModel: model).add([url("/tmp/x")], to: CollectionID())
        #expect(result == nil)
    }

    // MARK: Intake

    @Test func intakeAddsToTheOnlyCollectionWithoutAsking() async {
        let (model, _) = makeModel([SampleCollections.enpass])
        let intake = ExternalSourceIntake(appModel: model) { _ in
            Issue.record("must not ask")
            return nil
        }
        let outcome = await intake.receive([url("/Users/preview/notes.txt")])
        #expect(
            outcome
                == .added(
                    collectionID: SampleCollections.enpass.id,
                    CollectionSourceAdder.Result(addedCount: 1, skippedCount: 0)))
    }

    @Test func intakeAsksAndHonorsTheChoiceOrTheDismissal() async {
        let (model, _) = makeModel([SampleCollections.enpass, SampleCollections.dotfiles])
        var offered: [CollectionChoice.Option] = []
        let picking = ExternalSourceIntake(appModel: model) { options in
            offered = options
            return SampleCollections.dotfiles.id
        }
        let outcome = await picking.receive([url("/Users/preview/.vimrc")])
        #expect(offered.map(\.name) == ["Dotfiles", "Enpass"])
        #expect(
            outcome
                == .added(
                    collectionID: SampleCollections.dotfiles.id,
                    CollectionSourceAdder.Result(addedCount: 1, skippedCount: 0)))

        let dismissing = ExternalSourceIntake(appModel: model) { _ in nil }
        #expect(await dismissing.receive([url("/Users/preview/.vimrc")]) == .dismissed)
    }

    @Test func intakeWithoutCollectionsOrFilesAddsNothing() async {
        let (model, _) = makeModel([])
        let intake = ExternalSourceIntake(appModel: model) { _ in nil }
        #expect(!intake.acceptsFiles)
        #expect(await intake.receive([url("/Users/preview/a")]) == .noCollections)
        #expect(await intake.receive([URL(string: "https://example.com")!]) == .nothingAdded)
    }
}
