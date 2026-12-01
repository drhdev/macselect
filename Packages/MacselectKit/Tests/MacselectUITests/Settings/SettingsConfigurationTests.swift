import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Settings: configuration and freshness")
struct SettingsConfigurationTests {
    private struct Fixture {
        let model: SettingsModel
        let fileSystem = InMemoryFileSystem()
        let settings = InMemorySettingsStore()
        let collection = BackupCollection(name: "Enpass")

        init() {
            var services = ServiceContainer.preview(collections: [collection])
            services.fileSystem = fileSystem
            services.settings = settings
            let appModel = AppModel(services: services)
            appModel.replaceCollections([collection])
            model = SettingsModel(appModel: appModel)
        }

        var paths: AppPaths { model.appModel.services.paths }

        func addConfigurationFiles() async {
            await fileSystem.addDirectory(paths.collectionsDirectory.path(percentEncoded: false))
            await fileSystem.addFile(paths.settingsFile.path(percentEncoded: false), contents: Data("{}".utf8))
        }

        var tree: [TreeNode] { model.appModel.collections.first?.tree ?? [] }
    }

    private func itemPaths(_ tree: [TreeNode]) -> [String] {
        TargetTreeLookup.allNodes(in: tree).compactMap { node in
            if case .item(let item) = node { return item.source.path }
            return nil
        }
    }

    // MARK: Include configuration

    @Test func includesCollectionsAndSettingsInOneFolderAndUndoes() async throws {
        let fixture = Fixture()
        await fixture.addConfigurationFiles()
        let undoManager = makeUndoManager()

        undoManager.beginUndoGrouping()
        await fixture.model.includeConfiguration(in: fixture.collection.id, undoManager: undoManager)
        undoManager.endUndoGrouping()

        guard case .folder(let folder) = fixture.tree.first, fixture.tree.count == 1 else {
            Issue.record("expected one folder")
            return
        }
        #expect(folder.name == ConfigurationInclusion.folderName)
        #expect(
            itemPaths(fixture.tree) == [
                fixture.paths.collectionsDirectory.path(percentEncoded: false),
                fixture.paths.settingsFile.path(percentEncoded: false),
            ])
        guard case .item(let collectionsItem) = folder.children.first else {
            Issue.record("expected an item")
            return
        }
        #expect(collectionsItem.exclude.contains("*.tmp"))
        #expect(fixture.model.configurationInclusion == .added(count: 2, collectionName: "Enpass"))

        undoManager.undo()
        #expect(fixture.tree.isEmpty)
    }

    @Test func undoGoesToTheMainWindowWhileTheEditorIsOpen() async {
        let fixture = Fixture()
        await fixture.addConfigurationFiles()
        let editor = EditorModel(sourceLocation: URL(filePath: "/Users/test"))
        editor.collection = fixture.collection
        let mainUndo = makeUndoManager()
        editor.undoManager = mainUndo
        fixture.model.appModel.openEditor = editor
        let settingsUndo = makeUndoManager()

        // No group is open on the settings window's manager: registering there would fail the test.
        mainUndo.beginUndoGrouping()
        await fixture.model.includeConfiguration(in: fixture.collection.id, undoManager: settingsUndo)
        mainUndo.endUndoGrouping()

        #expect(!settingsUndo.canUndo)
        #expect(mainUndo.canUndo)
        #expect(editor.collection?.tree.isEmpty == false)
        mainUndo.undo()
        #expect(fixture.tree.isEmpty)
        #expect(editor.collection?.tree.isEmpty == true)
    }

    @Test func neverAddsHistoryTemporaryFilesOrLocks() {
        let paths = AppPaths(
            root: URL(filePath: "/Test/home", directoryHint: .isDirectory), userHome: URL(filePath: "/Users/test"),
            temporaryRoot: URL(filePath: "/Test/home/tmp", directoryHint: .isDirectory))
        let urls = ConfigurationInclusion.configurationURLs(paths: paths)
        #expect(urls == [paths.collectionsDirectory, paths.settingsFile])
        #expect(!urls.contains(paths.historyDirectory))
        #expect(
            !urls.contains { $0.path(percentEncoded: false).hasPrefix(paths.temporaryRoot.path(percentEncoded: false)) }
        )
    }

    @Test func includingTwiceAddsNothingNew() async {
        let fixture = Fixture()
        await fixture.addConfigurationFiles()
        await fixture.model.includeConfiguration(in: fixture.collection.id, undoManager: nil)
        let first = fixture.tree
        await fixture.model.includeConfiguration(in: fixture.collection.id, undoManager: nil)
        #expect(fixture.tree == first)
        #expect(fixture.model.configurationInclusion == .alreadyIncluded(collectionName: "Enpass"))
    }

    @Test func missingFilesAreReportedAndNothingChanges() async {
        let fixture = Fixture()
        await fixture.model.includeConfiguration(in: fixture.collection.id, undoManager: nil)
        #expect(fixture.tree.isEmpty)
        #expect(fixture.model.configurationInclusion == .notFound)
    }

    @Test func anExistingConfigurationFolderIsReused() throws {
        let existing = FolderNode(name: ConfigurationInclusion.folderName)
        let tree = try ConfigurationInclusion.tree(
            adding: [URL(filePath: "/x/settings.json")], to: [.folder(existing)], home: URL(filePath: "/Users/test"),
            bookmarks: [:], treeEditor: StubTreeEditor())
        #expect(tree.count == 1)
        #expect(tree.first?.children?.count == 1)
    }

    // MARK: Freshness warning

    @Test func defaultFreshnessWarningIsSavedAndClamped() async throws {
        let fixture = Fixture()
        await fixture.model.setDefaultMaxAgeDays(45)?.value
        #expect(try await fixture.settings.load().defaultMaxAgeDays == 45)
        #expect(fixture.model.settings.defaultMaxAgeDays == 45)

        await fixture.model.setDefaultMaxAgeDays(0)?.value
        #expect(fixture.model.settings.defaultMaxAgeDays == 1)
        await fixture.model.setDefaultMaxAgeDays(100_000)?.value
        #expect(fixture.model.settings.defaultMaxAgeDays == 3650)

        await fixture.model.setDefaultMaxAgeDays(nil)?.value
        #expect(try await fixture.settings.load().defaultMaxAgeDays == nil)
    }

    @Test func quickFreshnessChangesKeepEveryStep() async throws {
        let fixture = Fixture()
        fixture.model.setDefaultMaxAgeDays(30)
        for _ in 0..<5 {
            fixture.model.setDefaultMaxAgeDays((fixture.model.settings.defaultMaxAgeDays ?? 0) + 1)
        }
        #expect(fixture.model.settings.defaultMaxAgeDays == 35)
        await fixture.model.freshnessSaveTask?.value
        #expect(try await fixture.settings.load().defaultMaxAgeDays == 35)
    }

    @Test func freshnessChangeResolvesTheOpenEditorAgain() {
        let fixture = Fixture()
        let editor = EditorModel(sourceLocation: URL(filePath: "/Users/test"))
        editor.collection = fixture.collection
        fixture.model.appModel.openEditor = editor
        #expect(editor.resolveTask == nil)
        fixture.model.setDefaultMaxAgeDays(10)
        #expect(editor.resolveTask != nil)
        #expect(editor.isResolving)
    }
}
