import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Sidebar: symbol, color and drop")
struct SidebarTests {
    private static let home = URL(filePath: "/Users/preview", directoryHint: .isDirectory)

    private func makeModel(_ collections: [BackupCollection] = [SampleCollections.enpass])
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

    private func stored(_ id: CollectionID, in store: InMemoryCollectionStore) async -> BackupCollection? {
        await store.loadAll().collections.first { $0.id == id }
    }

    private func rootItemPaths(_ collection: BackupCollection?) -> [String] {
        (collection?.tree ?? []).compactMap { node in
            if case .item(let item) = node { return item.source.path }
            return nil
        }
    }

    // MARK: Symbol and color

    @Test func symbolChangeIsSavedAndUndoable() async {
        let (model, store) = makeModel()
        let id = SampleCollections.enpass.id
        let undo = makeUndoManager()
        grouped(undo) { model.setSymbol("book", of: id, undoManager: undo) }
        #expect(model.collections.first?.symbol == "book")
        #expect(undo.undoActionName == "Change Symbol")
        #expect(await eventually { await stored(id, in: store)?.symbol == "book" })

        undo.undo()
        #expect(model.collections.first?.symbol == "key.fill")
        #expect(await eventually { await stored(id, in: store)?.symbol == "key.fill" })
        undo.redo()
        #expect(model.collections.first?.symbol == "book")
    }

    @Test func colorChangeReachesTheOpenEditorAndIsUndoable() {
        let (model, _) = makeModel()
        let id = SampleCollections.enpass.id
        let editor = EditorModel(sourceLocation: Self.home)
        editor.collection = SampleCollections.enpass
        let undo = makeUndoManager()
        grouped(undo) { model.setColor(.orange, of: id, undoManager: undo, editor: editor) }
        #expect(model.collections.first?.color == .orange)
        #expect(editor.collection?.color == .orange)
        #expect(undo.undoActionName == "Change Color")
        undo.undo()
        #expect(model.collections.first?.color == .blue)
        #expect(editor.collection?.color == .blue)
    }

    @Test func unchangedOrEmptySymbolRegistersNoUndo() {
        let (model, _) = makeModel()
        let id = SampleCollections.enpass.id
        let undo = makeUndoManager()
        // No undo group is open: registering an undo step here would raise.
        model.setSymbol("key.fill", of: id, undoManager: undo)
        model.setSymbol("", of: id, undoManager: undo)
        #expect(model.collections.first?.symbol == "key.fill")
        #expect(!undo.canUndo)
    }

    @Test func symbolChoicesAreUniqueAndKeepAnUnknownCurrentSymbol() {
        let names = CollectionAppearanceChoices.symbols.map(\.name)
        #expect(Set(names).count == names.count)
        #expect(names.contains("archivebox"))
        #expect(CollectionAppearanceChoices.symbols(including: "key.fill").map(\.name) == names)
        #expect(CollectionAppearanceChoices.symbols(including: "").map(\.name) == names)
        let withUnknown = CollectionAppearanceChoices.symbols(including: "leaf")
        #expect(withUnknown.first?.name == "leaf")
        #expect(withUnknown.count == names.count + 1)
    }

    @Test func everyColorHasASpokenName() {
        let titles = CollectionColor.allCases.map { String(localized: CollectionAppearanceChoices.title(of: $0)) }
        #expect(titles.allSatisfy { !$0.isEmpty })
        #expect(Set(titles).count == CollectionColor.allCases.count)
    }

    // MARK: Drop onto a row

    @Test func dropAcceptsOnlyFileURLs() throws {
        let web = try #require(URL(string: "https://example.com/file"))
        #expect(SidebarDrop.accepts([URL(filePath: "/Users/preview/.zshrc")]))
        #expect(SidebarDrop.accepts([web, URL(filePath: "/Users/preview/.zshrc")]))
        #expect(!SidebarDrop.accepts([web]))
        #expect(!SidebarDrop.accepts([]))
    }

    @Test func droppedFilesAreAddedToThatCollectionAtTheRoot() async throws {
        let (model, store) = makeModel([SampleCollections.enpass, SampleCollections.dotfiles])
        let target = SampleCollections.dotfiles.id
        let web = try #require(URL(string: "https://example.com/file"))
        let undo = makeUndoManager()
        undo.beginUndoGrouping()
        let result = await SidebarDrop(appModel: model).receive(
            [URL(filePath: "/Users/preview/.vimrc"), web], on: target, editor: nil, undoManager: undo)
        undo.endUndoGrouping()
        #expect(result == CollectionSourceAdder.Result(addedCount: 1, skippedCount: 0))

        let dotfiles = model.collections.first { $0.id == target }
        #expect(rootItemPaths(dotfiles).last == "~/.vimrc")
        #expect(model.collections.first?.tree == SampleCollections.enpass.tree)
        #expect(await eventually { await rootItemPaths(stored(target, in: store)).contains("~/.vimrc") })

        undo.undo()
        #expect(model.collections.first { $0.id == target }?.tree == SampleCollections.dotfiles.tree)
    }

    @Test func dropReachesTheEditorWorkingCopy() async {
        let (model, _) = makeModel()
        let id = SampleCollections.enpass.id
        let editor = EditorModel(sourceLocation: Self.home)
        editor.collection = SampleCollections.enpass
        await SidebarDrop(appModel: model).receive(
            [URL(filePath: "/Users/preview/Documents/notes.txt")], on: id, editor: editor, undoManager: nil)
        #expect(rootItemPaths(editor.collection).contains("~/Documents/notes.txt"))
    }

    @Test func dropWithoutFilesOrCollectionAddsNothing() async throws {
        let (model, _) = makeModel()
        let web = try #require(URL(string: "https://example.com/file"))
        let drop = SidebarDrop(appModel: model)
        #expect(await drop.receive([web], on: SampleCollections.enpass.id, editor: nil, undoManager: nil) == nil)
        #expect(
            await drop.receive(
                [URL(filePath: "/Users/preview/.zshrc")], on: CollectionID(), editor: nil, undoManager: nil) == nil)
        #expect(model.collections.first?.tree == SampleCollections.enpass.tree)
    }
}
