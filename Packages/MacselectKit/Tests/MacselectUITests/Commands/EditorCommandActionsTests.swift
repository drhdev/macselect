import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import SwiftUI
import Testing

@testable import MacselectUI

@MainActor
@Suite("Menu commands of the editor")
struct EditorCommandActionsTests {
    private func actions(_ fixture: TargetFixture) -> EditorCommandActions {
        EditorCommandActions(editor: fixture.editor, appModel: fixture.appModel)
    }

    /// The `Shell` folder of the dotfiles sample and its first item (`~/.zshrc`).
    private func shellFolderAndItem(_ fixture: TargetFixture) throws -> (folder: TreeNode, item: TreeNode) {
        let folder = try #require(fixture.first(.folder))
        let item = try #require(folder.children?.first)
        return (folder, item)
    }

    @Test func everythingIsDisabledWithoutACollection() {
        let fixture = TargetFixture()
        fixture.editor.collection = nil
        fixture.editor.sourceSelection = [URL(filePath: "/Users/preview/.zshrc")]
        let actions = actions(fixture)
        #expect(!actions.canCreateFolder)
        #expect(!actions.canRename)
        #expect(!actions.canReassign)
        #expect(!actions.canAddSelection)
        #expect(!actions.canShowInSource)
        #expect(!actions.canShowInTarget)
        #expect(!actions.canUseSourcePane)
        #expect(!actions.canQuickLook(.constant(nil)))
    }

    @Test func newFolderIsCreatedUndoablyAndActivatesTheTarget() throws {
        let fixture = TargetFixture()
        let actions = actions(fixture)
        #expect(actions.canCreateFolder)
        let before = fixture.tree
        fixture.undoManager.beginUndoGrouping()
        actions.createFolder()
        fixture.undoManager.endUndoGrouping()
        #expect(fixture.tree.count == before.count + 1)
        #expect(fixture.editor.renamingNodeID != nil)
        #expect(fixture.editor.activePane == .target)
        fixture.undoManager.undo()
        #expect(fixture.tree == before)
    }

    @Test func renameAndReassignFollowTheTreeSelection() throws {
        let fixture = TargetFixture()
        let (folder, item) = try shellFolderAndItem(fixture)
        let actions = actions(fixture)
        #expect(!actions.canRename)
        #expect(!actions.canReassign)

        fixture.editor.targetSelection = [folder.id]
        #expect(actions.canRename)
        #expect(!actions.canReassign)

        fixture.editor.targetSelection = [item.id]
        #expect(actions.canReassign)
        actions.reassign()
        #expect(fixture.editor.reassigningNodeID == item.id)

        actions.rename()
        #expect(fixture.editor.renamingNodeID == item.id)
        // While the name is edited, the menu leaves the keyboard to the text field.
        #expect(!actions.canRename)
        #expect(!actions.canShowInSource)
        #expect(!actions.canCreateFolder)
    }

    @Test func showInSourceOpensTheItemsFolder() throws {
        let fixture = TargetFixture()
        let (_, item) = try shellFolderAndItem(fixture)
        fixture.editor.targetSelection = [item.id]
        let actions = actions(fixture)
        #expect(actions.canShowInSource)
        actions.showInSource()
        #expect(fixture.editor.sourceLocation.path(percentEncoded: false).hasPrefix("/Users/preview"))
        #expect(fixture.editor.sourceSelection.map { $0.lastPathComponent } == [".zshrc"])
        #expect(fixture.editor.activePane == .source)
    }

    @Test func showInTargetSelectsTheEntryAndExpandsItsFolders() throws {
        let fixture = TargetFixture()
        let (folder, item) = try shellFolderAndItem(fixture)
        let editor = fixture.editor
        let actions = actions(fixture)
        editor.sourceSelection = [URL(filePath: "/Users/preview/.zshrc")]
        editor.updateHighlightsForSourceSelection(home: TargetFixture.home)
        #expect(editor.highlightedNodeIDs == [item.id])
        #expect(actions.canShowInTarget)

        actions.showInTarget()
        #expect(editor.targetSelection == [item.id])
        #expect(editor.expandedFolderIDs.contains(folder.id))
        #expect(editor.activePane == .target)
    }

    @Test func showInTargetNeedsAMatchingEntry() {
        let fixture = TargetFixture()
        let editor = fixture.editor
        editor.sourceSelection = [URL(filePath: "/Users/preview/Movies")]
        editor.updateHighlightsForSourceSelection(home: TargetFixture.home)
        #expect(!actions(fixture).canShowInTarget)
    }

    @Test func addToCollectionNeedsASourceSelection() async {
        let fixture = TargetFixture()
        // The addition runs in its own task, outside any undo group the test could open.
        fixture.editor.undoManager = nil
        let actions = actions(fixture)
        #expect(!actions.canAddSelection)
        fixture.editor.sourceSelection = [URL(filePath: "/Users/preview/.vimrc")]
        #expect(actions.canAddSelection)
        actions.addSelection()
        #expect(
            await eventually {
                TargetTreeLookup.allNodes(in: fixture.tree).contains { node in
                    if case .item(let item) = node { return item.source.path == "~/.vimrc" }
                    return false
                }
            })
    }

    @Test func sourcePaneCommandsOpenTabsAndGoToFolder() {
        let fixture = TargetFixture()
        let actions = actions(fixture)
        #expect(actions.canUseSourcePane)
        #expect(!actions.canGoBack)
        actions.newTab()
        #expect(fixture.editor.sourceTabs.count == 2)
        actions.goToFolder()
        #expect(fixture.editor.isGoToFolderPresented)
        #expect(fixture.editor.activePane == .source)
        #expect(actions.canGoToEnclosingFolder)
    }

    @Test func quickLookTogglesThePublishedPreview() {
        let fixture = TargetFixture()
        let file = URL(filePath: "/Users/preview/.zshrc")
        fixture.editor.sourceContents = [
            FileItem(url: file, name: ".zshrc", isDirectory: false, isPackage: false, size: 10, modificationDate: nil)
        ]
        fixture.editor.sourceSelection = [file]
        var previewed: URL?
        let binding = Binding<URL?>(get: { previewed }, set: { previewed = $0 })
        let actions = actions(fixture)

        #expect(!actions.canQuickLook(nil))
        #expect(actions.canQuickLook(binding))
        actions.toggleQuickLook(binding)
        #expect(previewed == file)
        actions.toggleQuickLook(binding)
        #expect(previewed == nil)
    }
}
