import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+Target: editing with undo")
struct EditorModelTargetEditingTests {
    @Test func createFolderAtRootSelectsAndStartsRenaming() throws {
        let fixture = TargetFixture()
        var id: NodeID?
        try fixture.step { () throws(MacselectError) in
            id = try fixture.editor.createTargetFolder(using: fixture.services.treeEditor)
        }
        #expect(fixture.rootNames.last == "New Folder")
        #expect(fixture.editor.targetSelection == Set([id].compactMap { $0 }))
        #expect(fixture.editor.renamingNodeID == id)

        fixture.editor.targetSelection = []
        try fixture.step { () throws(MacselectError) in
            _ = try fixture.editor.createTargetFolder(using: fixture.services.treeEditor)
        }
        #expect(fixture.rootNames.suffix(2) == ["New Folder", "New Folder 2"])
    }

    @Test func createFolderInsideSelectedFolderExpandsIt() throws {
        let fixture = TargetFixture()
        let folder = try #require(fixture.first(.folder))
        fixture.editor.targetSelection = [folder.id]
        try fixture.step { () throws(MacselectError) in
            _ = try fixture.editor.createTargetFolder(using: fixture.services.treeEditor)
        }
        let children = try #require(fixture.editor.targetNode(folder.id)?.children)
        #expect(children.last?.displayName == "New Folder")
        #expect(fixture.editor.expandedFolderIDs.contains(folder.id))
    }

    @Test func undoAndRedoOfAFolder() throws {
        let fixture = TargetFixture()
        let before = fixture.tree
        try fixture.step { () throws(MacselectError) in
            _ = try fixture.editor.createTargetFolder(using: fixture.services.treeEditor)
        }
        let after = fixture.tree
        #expect(fixture.undoManager.undoActionName == "New Folder")

        fixture.undoManager.undo()
        #expect(fixture.tree == before)
        #expect(fixture.editor.targetSelection.isEmpty)
        #expect(fixture.editor.renamingNodeID == nil)

        fixture.undoManager.redo()
        #expect(fixture.tree == after)
    }

    @Test func renameEndsRenamingAndIsUndoable() throws {
        let fixture = TargetFixture()
        let item = try #require(fixture.first(.item))
        fixture.editor.targetSelection = [item.id]
        fixture.editor.beginRenamingSelection()
        #expect(fixture.editor.renamingNodeID == item.id)

        try fixture.step { () throws(MacselectError) in
            try fixture.editor.renameTargetNode(item.id, to: "zsh-config", using: fixture.services.treeEditor)
        }
        #expect(fixture.editor.renamingNodeID == nil)
        #expect(fixture.editor.targetNode(item.id)?.displayName == "zsh-config")

        fixture.undoManager.undo()
        #expect(fixture.editor.targetNode(item.id)?.displayName == item.displayName)
    }

    @Test func renameToTheSameNameRegistersNoUndo() throws {
        let fixture = TargetFixture()
        let item = try #require(fixture.first(.item))
        // Without an open undo group: registering an undo step here would raise.
        try fixture.editor.renameTargetNode(item.id, to: item.displayName, using: fixture.services.treeEditor)
        #expect(!fixture.undoManager.canUndo)
    }

    @Test func removeSelectionAndUndo() throws {
        let fixture = TargetFixture()
        let before = fixture.tree
        let folder = try #require(fixture.first(.folder))
        fixture.editor.targetSelection = [folder.id]
        try fixture.step { () throws(MacselectError) in
            fixture.editor.removeSelectedTargetNodes(using: fixture.services.treeEditor)
        }
        #expect(fixture.editor.targetNode(folder.id) == nil)
        #expect(fixture.editor.targetSelection.isEmpty)

        fixture.undoManager.undo()
        #expect(fixture.tree == before)
    }

    @Test func replacingANodeKeepsItsPlace() throws {
        let fixture = TargetFixture()
        guard case .item(var item) = try #require(fixture.tree.last) else {
            Issue.record("Expected an item at the end of the root")
            return
        }
        item.exclude = ["*.sock", "known_hosts.old"]
        try fixture.step { () throws(MacselectError) in
            try fixture.editor.replaceTargetNode(.item(item), using: fixture.services.treeEditor)
        }
        #expect(fixture.tree.last == .item(item))
        #expect(fixture.undoManager.undoActionName == "Change Exclusions")
    }

    @Test func insertionPositionFollowsTheSelection() throws {
        let fixture = TargetFixture()
        #expect(fixture.editor.insertionPosition == .root)
        let folder = try #require(fixture.first(.folder))
        fixture.editor.targetSelection = [folder.id]
        #expect(fixture.editor.insertionPosition == TreePosition(parent: folder.id))
        let child = try #require(folder.children?.first)
        fixture.editor.targetSelection = [child.id]
        #expect(fixture.editor.insertionPosition == TreePosition(parent: folder.id, index: 1))
    }

    @Test func undoIsDroppedWhenAnotherCollectionOpens() throws {
        let fixture = TargetFixture()
        try fixture.step { () throws(MacselectError) in
            _ = try fixture.editor.createTargetFolder(using: fixture.services.treeEditor)
        }
        fixture.editor.collection = SampleCollections.enpass
        fixture.editor.targetCollectionSelectionDidChange()
        #expect(!fixture.undoManager.canUndo)
        #expect(fixture.editor.renamingNodeID == nil)
        #expect(fixture.editor.targetSelection.isEmpty)
    }

    @Test func applyingAConflictSuggestionRenamesTheSecondEntry() throws {
        let first = ItemNode(source: SourceRef(path: "~/.ssh/config"))
        let second = ItemNode(source: SourceRef(path: "~/.config/git/config"))
        let fixture = TargetFixture(BackupCollection(name: "Configs", tree: [.item(first), .item(second)]))
        let conflict = PathConflict(
            targetPath: "config", nodeIDs: [first.id, second.id], suggestedName: "config (git)")
        try fixture.step { () throws(MacselectError) in
            try fixture.editor.applySuggestedName(of: conflict, using: fixture.services.treeEditor)
        }
        #expect(fixture.rootNames == ["config", "config (git)"])
    }
}
