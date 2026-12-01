import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+Search: searching the visible folder and its subfolders")
struct EditorModelSourceSearchTests {
    let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)

    private func makeFileSystem() async -> InMemoryFileSystem {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addFile("/Users/test/Report.pdf", size: 10)
        await fileSystem.addFile("/Users/test/Documents/report-2026.txt", size: 10)
        await fileSystem.addFile("/Users/test/Documents/Deep/Old/Résumé report.txt", size: 10)
        await fileSystem.addFile("/Users/test/Documents/notes.txt", size: 10)
        await fileSystem.addFile("/Users/test/.reports", size: 10)
        await fileSystem.addFile("/Users/test/Photos.photoslibrary/report.db", size: 10)
        await fileSystem.addFile("/Users/test/Locked/report.txt", size: 10)
        await fileSystem.addDirectory("/Users/test/Locked/Inner", access: .noAccess)
        await fileSystem.addFile("/Users/test/Locked/Inner/report-secret.txt", size: 10)
        return fileSystem
    }

    private func search(_ text: String, in editor: EditorModel, using fileSystem: any FileSystemReading) async {
        editor.sourceSearchText = text
        await editor.searchSource(using: fileSystem)
    }

    @Test func findsMatchesBelowTheVisibleFolderIgnoringCaseAndDiacritics() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        await search("REPORT", in: editor, using: fileSystem)
        let names = editor.sourceSearchResults.map(\.name)
        // Breadth first: the visible folder first, then deeper levels.
        #expect(names.first == "Report.pdf")
        #expect(names.contains("report-2026.txt"))
        #expect(names.contains("Résumé report.txt"))
        #expect(names.contains("report.txt"))
        #expect(!names.contains("notes.txt"))
        #expect(editor.isSearchingSource == false)
        #expect(editor.isSourceSearchActive)

        await search("resume", in: editor, using: fileSystem)
        #expect(editor.sourceSearchResults.map(\.name) == ["Résumé report.txt"])
    }

    @Test func doesNotDescendIntoPackagesAndSkipsUnreadableFolders() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        await search("report", in: editor, using: fileSystem)
        let names = editor.sourceSearchResults.map(\.name)
        #expect(!names.contains("report.db"))
        #expect(!names.contains("report-secret.txt"))
    }

    @Test func findsHiddenEntriesOnlyWhileTheyAreShown() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        await search("reports", in: editor, using: fileSystem)
        #expect(editor.sourceSearchResults.isEmpty)

        editor.showHiddenFiles = true
        await editor.searchSource(using: fileSystem)
        #expect(editor.sourceSearchResults.map(\.name) == [".reports"])
    }

    @Test func stopsAtTheResultLimit() async {
        let fileSystem = InMemoryFileSystem()
        let total = EditorModel.sourceSearchResultLimit + 20
        for index in 0..<total {
            await fileSystem.addFile("/Users/test/Many/file-\(index).txt", size: 1)
        }
        let editor = EditorModel(sourceLocation: home)
        await search("file-", in: editor, using: fileSystem)
        #expect(editor.sourceSearchResults.count == EditorModel.sourceSearchResultLimit)
        #expect(editor.isSourceSearchCapped)
    }

    @Test func emptyTextAndClearingEndTheSearch() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        await search("report", in: editor, using: fileSystem)
        #expect(!editor.sourceSearchResults.isEmpty)

        await search("   ", in: editor, using: fileSystem)
        #expect(editor.sourceSearchResults.isEmpty)
        #expect(!editor.isSourceSearchActive)

        await search("report", in: editor, using: fileSystem)
        editor.clearSourceSearch()
        #expect(editor.sourceSearchText.isEmpty)
        #expect(editor.sourceSearchResults.isEmpty)
        #expect(editor.isSearchingSource == false)
    }

    @Test func selectedItemsComeFromTheResultsWhileTheyAreShown() async throws {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        await search("report", in: editor, using: fileSystem)
        let deep = try #require(editor.sourceSearchResults.first { $0.name == "Résumé report.txt" })
        editor.sourceSelection = [deep.url]
        #expect(editor.selectedSourceItems.map(\.url) == [deep.url])

        editor.clearSourceSearch()
        #expect(editor.sourceSelection.isEmpty)
        #expect(editor.selectedSourceItems.isEmpty)
    }

    @Test func resultsOfASearchWhoseTextChangedMeanwhileAreDropped() async {
        let inner = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        let fileSystem = InterferingFileSystem(inner: inner) {
            editor.sourceSearchText = "notes"
        }
        await search("report", in: editor, using: fileSystem)
        #expect(editor.sourceSearchResults.isEmpty)
    }

    @Test func cancelledSearchPublishesNothing() async {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        editor.sourceSearchText = "report"
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            await editor.searchSource(using: fileSystem)
        }
        await task.value
        #expect(editor.sourceSearchResults.isEmpty)
    }

    @Test func resultFolderIsRelativeToTheSearchedFolder() async throws {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        await search("report", in: editor, using: fileSystem)
        let deep = try #require(editor.sourceSearchResults.first { $0.name == "Résumé report.txt" })
        let top = try #require(editor.sourceSearchResults.first { $0.name == "Report.pdf" })
        #expect(editor.searchResultFolder(of: deep, home: home) == "Documents/Deep/Old")
        #expect(editor.searchResultFolder(of: top, home: home) == "~")
    }

    @Test func revealingAResultOpensItsFolderAndEndsTheSearch() async throws {
        let fileSystem = await makeFileSystem()
        let editor = EditorModel(sourceLocation: home)
        await search("2026", in: editor, using: fileSystem)
        let result = try #require(editor.sourceSearchResults.first)
        editor.revealSearchResult(result.url)
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test/Documents")
        #expect(editor.sourceSelection == [result.url])
        #expect(!editor.isSourceSearchActive)
        #expect(editor.sourceSearchResults.isEmpty)
    }
}

/// Runs `interfere` on the main actor before each folder is listed, to change the editor mid-search.
private struct InterferingFileSystem: FileSystemReading {
    let inner: InMemoryFileSystem
    let interfere: @MainActor @Sendable () -> Void

    func item(at url: URL) async throws(MacselectError) -> FileItem {
        try await inner.item(at: url)
    }

    func contentsOfDirectory(at url: URL, includeHidden: Bool) async throws(MacselectError) -> [FileItem] {
        await interfere()
        return try await inner.contentsOfDirectory(at: url, includeHidden: includeHidden)
    }

    func subtree(at url: URL, excluding patterns: [ExcludePattern]) async throws(MacselectError) -> [FileItem] {
        try await inner.subtree(at: url, excluding: patterns)
    }

    func itemExists(at url: URL) async -> Bool {
        await inner.itemExists(at: url)
    }
}
