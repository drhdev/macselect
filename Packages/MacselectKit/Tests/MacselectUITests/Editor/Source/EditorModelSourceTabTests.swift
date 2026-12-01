import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+Source tabs and filter")
struct EditorModelSourceTabTests {
    private func folder(_ path: String) -> URL { SourcePath.folder(path: path) }

    private func keys(_ urls: [URL]) -> [String] { urls.map(SourcePath.key) }

    @Test func aNewEditorHasOneActiveTab() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        #expect(editor.sourceTabs.count == 1)
        #expect(editor.activeSourceTab.id == editor.activeSourceTabID)
        #expect(SourcePath.key(editor.sourceLocation) == "/a")
    }

    @Test func newTabOpensAfterTheActiveOneWithAnEmptyHistory() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.navigateSource(to: folder("/b"))
        let first = editor.activeSourceTabID
        editor.openSourceTab()
        #expect(keys(editor.sourceTabLocations) == ["/b", "/b"])
        #expect(editor.activeSourceTabID != first)
        #expect(editor.sourceBackStack.isEmpty)
        #expect(editor.sourceTabs.first?.backStack.map(SourcePath.key) == ["/a"])
    }

    @Test func openInNewTabShowsTheFolderAndKeepsTheOtherTab() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.openSourceTab(showing: URL(filePath: "/a/sub"))
        #expect(SourcePath.key(editor.sourceLocation) == "/a/sub")
        #expect(keys(editor.sourceTabLocations) == ["/a", "/a/sub"])
    }

    @Test func switchingTabsRestoresEachTabsFolderAndHistory() throws {
        let editor = EditorModel(sourceLocation: folder("/a"))
        let first = editor.activeSourceTabID
        editor.navigateSource(to: folder("/a/one"))
        editor.openSourceTab(showing: folder("/b"))
        let second = editor.activeSourceTabID
        editor.navigateSource(to: folder("/b/two"))
        editor.navigateSource(to: folder("/b/three"))
        editor.goBackInSource()

        editor.selectSourceTab(first)
        #expect(SourcePath.key(editor.sourceLocation) == "/a/one")
        #expect(keys(editor.sourceBackStack) == ["/a"])
        #expect(editor.sourceForwardStack.isEmpty)
        editor.goBackInSource()
        #expect(SourcePath.key(editor.sourceLocation) == "/a")

        editor.selectSourceTab(second)
        #expect(SourcePath.key(editor.sourceLocation) == "/b/two")
        #expect(keys(editor.sourceBackStack) == ["/b"])
        #expect(keys(editor.sourceForwardStack) == ["/b/three"])
        editor.goForwardInSource()
        #expect(SourcePath.key(editor.sourceLocation) == "/b/three")
        #expect(keys(editor.sourceTabLocations) == ["/a", "/b/three"])
    }

    @Test func switchingToAnotherFolderDropsContentsAndSelection() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        let first = editor.activeSourceTabID
        editor.openSourceTab(showing: folder("/b"))
        editor.sourceSelection = [URL(filePath: "/b/file")]
        editor.sourceContents = [
            FileItem(url: URL(filePath: "/b/file"), name: "file", isDirectory: false, size: 1, access: .readable)
        ]
        editor.selectSourceTab(first)
        #expect(editor.sourceSelection.isEmpty)
        #expect(editor.sourceContents.isEmpty)
    }

    @Test func selectingAnUnknownOrTheActiveTabDoesNothing() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.sourceSelection = [URL(filePath: "/a/x")]
        editor.selectSourceTab(UUID())
        editor.selectSourceTab(editor.activeSourceTabID)
        #expect(SourcePath.key(editor.sourceLocation) == "/a")
        #expect(editor.sourceSelection == [URL(filePath: "/a/x")])
    }

    @Test func closingTabsActivatesTheNeighborAndKeepsTheLastTab() throws {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.openSourceTab(showing: folder("/b"))
        editor.openSourceTab(showing: folder("/c"))
        let middle = try #require(editor.sourceTabs.dropFirst().first?.id)

        editor.closeSourceTab(middle)
        #expect(keys(editor.sourceTabLocations) == ["/a", "/c"])
        #expect(SourcePath.key(editor.sourceLocation) == "/c")

        editor.closeActiveSourceTab()
        #expect(keys(editor.sourceTabLocations) == ["/a"])
        #expect(SourcePath.key(editor.sourceLocation) == "/a")

        editor.closeActiveSourceTab()
        editor.closeSourceTab(UUID())
        #expect(keys(editor.sourceTabLocations) == ["/a"])
    }

    @Test func closingAnInactiveTabKeepsTheVisibleFolder() throws {
        let editor = EditorModel(sourceLocation: folder("/a"))
        let first = editor.activeSourceTabID
        editor.openSourceTab(showing: folder("/b"))
        editor.closeSourceTab(first)
        #expect(SourcePath.key(editor.sourceLocation) == "/b")
        #expect(editor.sourceTabs.count == 1)
    }

    @Test func navigationStaysTheSingleEntryAndOnlyTouchesTheActiveTab() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.openSourceTab(showing: folder("/b"))
        editor.revealInSource(URL(filePath: "/c/file.txt"))
        #expect(keys(editor.sourceTabLocations) == ["/a", "/c"])
        #expect(keys(editor.sourceBackStack) == ["/b"])
        #expect(editor.sourceTabs.first?.backStack.isEmpty == true)
    }

    // MARK: Filter

    @Test func filterScopeAndTextLiveInTheEditor() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.filterText = "*.json"
        editor.sourceFilter.scope = .newest
        editor.sourceFilter.newestCount = 3
        #expect(editor.sourceFilter.text == "*.json")
        #expect(editor.sourceFilter.selection == .newest(3))
        editor.openSourceTab()
        #expect(editor.sourceFilter.scope == .newest)
        #expect(editor.filterText == "*.json")
    }
}
