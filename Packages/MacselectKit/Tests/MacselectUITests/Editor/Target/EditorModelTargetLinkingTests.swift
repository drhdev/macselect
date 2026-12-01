import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+Target: saving, resolving, highlighting, Show in Source")
struct EditorModelTargetLinkingTests {
    private static let home = TargetFixture.home

    @Test func changedTreeIsSavedAndResolved() async throws {
        let fixture = TargetFixture()
        try fixture.step { () throws(MacselectError) in
            _ = try fixture.editor.createTargetFolder(using: fixture.services.treeEditor)
        }
        fixture.editor.collectionDidChange(appModel: fixture.appModel, services: fixture.services, debounce: .zero)
        await fixture.editor.resolveTask?.value
        let tree = fixture.tree
        #expect(fixture.appModel.collections.first?.tree == tree)
        let saved = await fixture.services.collections.loadAll()
        #expect(saved.collections.first?.tree == tree)
        #expect(fixture.editor.resolved != nil)
        #expect(!fixture.editor.isResolving)
    }

    @Test func newerChangeCancelsThePendingResolution() async {
        let fixture = TargetFixture()
        fixture.editor.collectionDidChange(
            appModel: fixture.appModel, services: fixture.services, debounce: .seconds(60))
        let first = fixture.editor.resolveTask
        fixture.editor.collectionDidChange(appModel: fixture.appModel, services: fixture.services, debounce: .zero)
        await fixture.editor.resolveTask?.value
        #expect(first?.isCancelled == true)
        #expect(fixture.editor.resolved != nil)
    }

    @Test func selectingAnItemHighlightsItsSource() throws {
        let fixture = TargetFixture()
        let ssh = try #require(fixture.tree.last)
        fixture.editor.targetSelection = [ssh.id]
        fixture.editor.updateHighlightsForTargetSelection(home: Self.home)
        #expect(fixture.editor.highlightedSourceURLs.map(TargetTreeLookup.pathKey) == ["/Users/preview/.ssh"])
    }

    @Test func selectingASourceInsideAnItemHighlightsTheItem() throws {
        let fixture = TargetFixture()
        let ssh = try #require(fixture.tree.last)
        fixture.editor.sourceSelection = [Self.home.appending(path: ".ssh/config")]
        fixture.editor.updateHighlightsForSourceSelection(home: Self.home)
        #expect(fixture.editor.highlightedNodeIDs == [ssh.id])
    }

    @Test func showInSourceOpensTheParentFolderAndSelectsTheItem() throws {
        let fixture = TargetFixture()
        let folder = try #require(fixture.first(.folder))
        let zshrc = try #require(folder.children?.first)
        fixture.editor.sourceLocation = Self.home.appending(path: "Documents")
        fixture.editor.targetSelection = [zshrc.id]
        #expect(fixture.editor.canShowTargetSelectionInSource)
        fixture.editor.showTargetSelectionInSource(home: Self.home)
        #expect(TargetTreeLookup.pathKey(fixture.editor.sourceLocation) == "/Users/preview")
        #expect(fixture.editor.sourceBackStack.last.map(TargetTreeLookup.pathKey) == "/Users/preview/Documents")
        #expect(fixture.editor.sourceSelection.map(TargetTreeLookup.pathKey) == ["/Users/preview/.zshrc"])

        fixture.editor.targetSelection = [folder.id]
        #expect(!fixture.editor.canShowTargetSelectionInSource)
    }
}
