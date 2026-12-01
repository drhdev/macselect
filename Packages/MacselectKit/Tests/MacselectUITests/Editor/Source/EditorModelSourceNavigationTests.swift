import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+Source navigation and tabs")
struct EditorModelSourceNavigationTests {
    let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)

    private func folder(_ path: String) -> URL { SourcePath.folder(path: path) }

    @Test func navigatingRecordsHistoryAndClearsForward() {
        let editor = EditorModel(sourceLocation: folder("/Users/test"))
        editor.navigateSource(to: folder("/Users/test/Documents"))
        editor.navigateSource(to: folder("/Users/test/Library"))
        #expect(editor.sourceBackStack.map(SourcePath.key) == ["/Users/test", "/Users/test/Documents"])
        editor.goBackInSource()
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test/Documents")
        #expect(editor.canGoForwardInSource)
        editor.navigateSource(to: folder("/Users/test/Desktop"))
        #expect(!editor.canGoForwardInSource)
    }

    @Test func backAndForwardRoundTrip() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.navigateSource(to: folder("/a/b"))
        editor.goBackInSource()
        editor.goForwardInSource()
        #expect(SourcePath.key(editor.sourceLocation) == "/a/b")
        #expect(editor.sourceForwardStack.isEmpty)
        #expect(editor.sourceBackStack.map(SourcePath.key) == ["/a"])
    }

    @Test func backAndForwardWithEmptyHistoryDoNothing() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.goBackInSource()
        editor.goForwardInSource()
        #expect(SourcePath.key(editor.sourceLocation) == "/a")
        #expect(!editor.canGoBackInSource)
    }

    @Test func navigatingToTheSameFolderKeepsHistoryButSelects() {
        let editor = EditorModel(sourceLocation: URL(filePath: "/a"))
        let file = URL(filePath: "/a/file.txt")
        editor.navigateSource(to: URL(filePath: "/a/", directoryHint: .isDirectory), selecting: [file])
        #expect(editor.sourceBackStack.isEmpty)
        #expect(editor.sourceSelection == [file])
    }

    @Test func navigationClearsContentsErrorAndSelection() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.sourceContents = [FileItem(url: URL(filePath: "/a/x"), name: "x", isDirectory: false, size: 1)]
        editor.sourceSelection = [URL(filePath: "/a/x")]
        editor.sourceError = .accessDenied(path: "/a")
        editor.navigateSource(to: folder("/b"))
        #expect(editor.sourceContents.isEmpty)
        #expect(editor.sourceSelection.isEmpty)
        #expect(editor.sourceError == nil)
    }

    @Test func enclosingFolderSelectsThePreviousFolder() {
        let editor = EditorModel(sourceLocation: folder("/Users/test/.ssh"))
        editor.goToEnclosingSourceFolder()
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test")
        #expect(editor.sourceSelection.map(SourcePath.key) == ["/Users/test/.ssh"])
    }

    @Test func enclosingFolderOfRootDoesNothing() {
        let editor = EditorModel(sourceLocation: folder("/"))
        editor.goToEnclosingSourceFolder()
        #expect(SourcePath.key(editor.sourceLocation) == "/")
        #expect(editor.sourceBackStack.isEmpty)
    }

    @Test func openingAFolderNavigatesButFilesAndPackagesStay() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        let file = FileItem(url: URL(filePath: "/a/f.txt"), name: "f.txt", isDirectory: false, size: 1)
        let package = FileItem(
            url: URL(filePath: "/a/P.app"), name: "P.app", isDirectory: true, isPackage: true, size: 1)
        let directory = FileItem(url: folder("/a/d"), name: "d", isDirectory: true, size: 0)
        editor.sourceContents = [file, package, directory]
        #expect(editor.activateSourceItems([file.url]) == file.url)
        #expect(editor.activateSourceItems([package.url]) == package.url)
        #expect(SourcePath.key(editor.sourceLocation) == "/a")
        #expect(editor.activateSourceItems([file.url, package.url]) == nil)
        #expect(editor.activateSourceItems([directory.url]) == nil)
        #expect(SourcePath.key(editor.sourceLocation) == "/a/d")
    }

    @Test func pathComponentsGoFromRootToTheVisibleFolder() {
        let editor = EditorModel(sourceLocation: folder("/Users/test/Documents"))
        let keys = editor.sourcePathComponents.map(SourcePath.key)
        #expect(keys == ["/", "/Users", "/Users/test", "/Users/test/Documents"])
    }

    @Test func recentLocationsAreUniqueNewestFirstAndSkipExcluded() {
        let editor = EditorModel(sourceLocation: folder("/c"))
        editor.sourceBackStack = [folder("/a"), folder("/b"), folder("/a"), folder("/c"), folder("/d")]
        let recents = editor.recentSourceLocations(limit: 5, excluding: [folder("/b")])
        #expect(recents.map(SourcePath.key) == ["/d", "/a"])
        #expect(editor.recentSourceLocations(limit: 1).map(SourcePath.key) == ["/d"])
    }

    // MARK: Tabs

    @Test func newTabKeepsTheVisibleFolderAndSwapsOnSelect() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.openSourceTab()
        #expect(editor.sourceTabLocations.map(SourcePath.key) == ["/a", "/a"])
        editor.navigateSource(to: folder("/b"))
        editor.selectSourceTab(at: 0)
        #expect(SourcePath.key(editor.sourceLocation) == "/a")
        #expect(editor.sourceTabs.map(SourcePath.key) == ["/b"])
        #expect(editor.sourceBackStack.isEmpty)
    }

    @Test func openInNewTabShowsTheFolder() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.openSourceTab(showing: URL(filePath: "/a/sub"))
        #expect(SourcePath.key(editor.sourceLocation) == "/a/sub")
        #expect(editor.sourceTabs.map(SourcePath.key) == ["/a"])
    }

    @Test func closingTabs() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.sourceTabs = [folder("/b"), folder("/c")]
        editor.closeSourceTab(at: 1)
        #expect(editor.sourceTabs.map(SourcePath.key) == ["/b"])
        editor.closeSourceTab(at: 5)
        #expect(editor.sourceTabs.count == 1)
        editor.closeActiveSourceTab()
        #expect(SourcePath.key(editor.sourceLocation) == "/b")
        #expect(editor.sourceTabs.isEmpty)
        editor.closeActiveSourceTab()
        #expect(SourcePath.key(editor.sourceLocation) == "/b")
    }

    @Test func selectingAnInvalidTabDoesNothing() {
        let editor = EditorModel(sourceLocation: folder("/a"))
        editor.selectSourceTab(at: 0)
        #expect(SourcePath.key(editor.sourceLocation) == "/a")
    }

    // MARK: Collection's last location

    @Test func restoresAndRemembersTheCollectionsLastLocation() {
        let editor = EditorModel(sourceLocation: folder("/Users/test"))
        var collection = SampleCollections.enpass
        collection.lastSourceLocation = SourceRef(path: "~/Documents/Enpass")
        editor.collection = collection
        editor.sourceBackStack = [folder("/x")]
        editor.restoreSourceLocation(home: home)
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test/Documents/Enpass")
        #expect(editor.sourceBackStack.isEmpty)

        editor.navigateSource(to: folder("/Users/test/.ssh"))
        editor.rememberSourceLocation(home: home)
        #expect(editor.collection?.lastSourceLocation?.path == "~/.ssh")
    }

    @Test func restoreWithoutRememberedLocationKeepsTheFolder() {
        let editor = EditorModel(sourceLocation: folder("/Users/test/Desktop"))
        editor.collection = SampleCollections.dotfiles
        editor.restoreSourceLocation(home: home)
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test/Desktop")
    }

    @Test func rememberWithoutCollectionDoesNothing() {
        let editor = EditorModel(sourceLocation: folder("/Users/test"))
        editor.rememberSourceLocation(home: home)
        #expect(editor.collection == nil)
    }

    // MARK: Links

    @Test func revealOpensTheFolderSelectsAndHighlights() {
        let editor = EditorModel(sourceLocation: folder("/"))
        let target = URL(filePath: "/Users/test/.ssh/config")
        editor.revealInSource(target)
        #expect(SourcePath.key(editor.sourceLocation) == "/Users/test/.ssh")
        #expect(editor.sourceSelection == [target])
        #expect(editor.isHighlightedInSource(URL(filePath: "/Users/test/.ssh/config")))
        #expect(!editor.isHighlightedInSource(URL(filePath: "/Users/test/.ssh")))
    }

    @Test func selectionHighlightsMatchingTargetNodes() throws {
        let editor = EditorModel(sourceLocation: folder("/Users/test"))
        editor.collection = SampleCollections.dotfiles
        editor.sourceSelection = [URL(filePath: "/Users/test/.ssh", directoryHint: .isDirectory)]
        editor.updateHighlightsForSourceSelection(home: home)
        let sshNode = try #require(
            SampleCollections.dotfiles.tree.first { if case .item = $0 { true } else { false } })
        #expect(editor.highlightedNodeIDs == [sshNode.id])

        editor.sourceSelection = []
        editor.updateHighlightsForSourceSelection(home: home)
        #expect(editor.highlightedNodeIDs.isEmpty)
    }

    @Test func selectionHighlightsNodesOfResolvedRuleMatches() {
        let editor = EditorModel(sourceLocation: folder("/Users/test"))
        let nodeID = NodeID()
        let match = URL(filePath: "/Users/test/Documents/Enpass/Vault_1.enpassbackup")
        editor.resolved = ResolvedCollection(
            collectionID: CollectionID(), resolvedAt: .now,
            entries: [
                ResolvedEntry(
                    nodeID: nodeID, sourceURL: match, targetPath: "Vault_1.enpassbackup", isDirectory: false,
                    size: 1, modificationDate: nil, status: .ok)
            ])
        editor.sourceSelection = [match]
        editor.updateHighlightsForSourceSelection(home: home)
        #expect(editor.highlightedNodeIDs == [nodeID])
    }
}
