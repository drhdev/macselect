import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+Source loading and Go to Folder")
struct EditorModelSourceLoadingTests {
    let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)

    private func makeFileSystem() async -> InMemoryFileSystem {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addFile("/Users/test/.zshrc", size: 10)
        await fileSystem.addFile("/Users/test/notes.txt", size: 20)
        await fileSystem.addDirectory("/Users/test/Library/Application Support/Enpass")
        await fileSystem.addDirectory("/Users/test/Library/Application Scripts")
        await fileSystem.addDirectory("/Users/test/Library/Preferences")
        await fileSystem.addDirectory("/Users/test/Library/.hidden")
        await fileSystem.addDirectory("/Users/test/Locked", access: .noAccess)
        return fileSystem
    }

    @Test func loadsOnlyVisibleEntriesUnlessHiddenAreShown() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        await editor.loadSourceContents(using: fileSystem)
        #expect(editor.sourceContents.map(\.name) == ["Library", "Locked", "notes.txt"])
        #expect(editor.sourceError == nil)

        editor.toggleHiddenFiles()
        await editor.loadSourceContents(using: fileSystem)
        #expect(editor.sourceContents.map(\.name).contains(".zshrc"))
    }

    @Test func loadingKeepsOnlySelectionThatIsStillVisible() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        editor.sourceSelection = [URL(filePath: "/Users/test/Library"), URL(filePath: "/Users/test/gone.txt")]
        await editor.loadSourceContents(using: fileSystem)
        #expect(editor.sourceSelection.map(SourcePath.key) == ["/Users/test/Library"])
        #expect(editor.selectedSourceItems.map(\.name) == ["Library"])
    }

    @Test func loadingAMissingFolderReportsTheError() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: SourcePath.folder(path: "/Users/test/Nowhere"))
        editor.sourceContents = [FileItem(url: URL(filePath: "/x"), name: "x", isDirectory: false, size: 0)]
        await editor.loadSourceContents(using: fileSystem)
        #expect(editor.sourceContents.isEmpty)
        #expect(editor.sourceError == .sourceMissing(path: "/Users/test/Nowhere"))
    }

    @Test func loadingAnUnreadableFolderReportsAccessDenied() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: SourcePath.folder(path: "/Users/test/Locked"))
        await editor.loadSourceContents(using: fileSystem)
        #expect(editor.sourceError == .accessDenied(path: "/Users/test/Locked"))
    }

    @Test func aCancelledLoadChangesNothing() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            await editor.loadSourceContents(using: fileSystem)
        }
        await task.value
        #expect(editor.sourceContents.isEmpty)
    }

    // MARK: Go to Folder

    @Test func completesFoldersCaseInsensitivelyWithoutHiddenOnes() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        let completions = await editor.folderCompletions(for: "~/Library/application s", home: home, using: fileSystem)
        #expect(
            completions.map(SourcePath.key) == [
                "/Users/test/Library/Application Scripts", "/Users/test/Library/Application Support",
            ])
        let all = await editor.folderCompletions(for: "~/Library/", home: home, using: fileSystem)
        #expect(all.map(\.lastPathComponent) == ["Application Scripts", "Application Support", "Preferences"])
    }

    @Test func hiddenFoldersAreCompletedAfterADot() {
        let parent = SourcePath.folder(path: "/Users/test")
        let items = [
            FileItem(url: parent.appending(path: ".ssh"), name: ".ssh", isDirectory: true, isHidden: true, size: 0),
            FileItem(url: parent.appending(path: "Library"), name: "Library", isDirectory: true, size: 0),
        ]
        #expect(SourcePathCompletion.completions(prefix: "", in: items).map(\.lastPathComponent) == ["Library"])
        #expect(SourcePathCompletion.completions(prefix: ".", in: items).map(\.lastPathComponent) == [".ssh"])
    }

    @Test func completionsOfAMissingFolderAreEmpty() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        #expect(await editor.folderCompletions(for: "/nope/x", home: home, using: fileSystem).isEmpty)
        #expect(await editor.folderCompletions(for: "", home: home, using: fileSystem).isEmpty)
    }

    @Test func goToFolderOpensFoldersAndClosesTheSheet() async throws {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: SourcePath.folder(path: "/"))
        editor.isGoToFolderPresented = true
        try await editor.goToFolder("~/Library/Application Support/", home: home, using: fileSystem)
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test/Library/Application Support")
        #expect(!editor.isGoToFolderPresented)
        #expect(editor.canGoBackInSource)
    }

    @Test func goToFolderWithAFileSelectsItInItsFolder() async throws {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: SourcePath.folder(path: "/"))
        try await editor.goToFolder("~/notes.txt", home: home, using: fileSystem)
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test")
        #expect(editor.sourceSelection.map(SourcePath.key) == ["/Users/test/notes.txt"])
    }

    @Test func goToFolderWithRelativePathStartsAtTheVisibleFolder() async throws {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        try await editor.goToFolder("Library/Preferences", home: home, using: fileSystem)
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test/Library/Preferences")
    }

    @Test func goToFolderWithMissingPathThrowsAndKeepsTheSheet() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        editor.isGoToFolderPresented = true
        await #expect(throws: MacselectError.sourceMissing(path: "/Users/test/Nowhere")) {
            try await editor.goToFolder("~/Nowhere", home: home, using: fileSystem)
        }
        await #expect(throws: MacselectError.self) {
            try await editor.goToFolder("   ", home: home, using: fileSystem)
        }
        #expect(editor.isGoToFolderPresented)
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test")
    }
}
