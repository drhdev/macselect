import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+Target: adding, dropping, reassigning, rule suggestions")
struct EditorModelTargetDropTests {
    private static let notes = TargetFixture.home.appending(path: "Documents/Notes.txt")

    @Test func addingSourcesCreatesItemsWithHomePlaceholderAndBookmark() async throws {
        let fixture = TargetFixture()
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.addSources([Self.notes], at: .root, services: fixture.services)
        }
        guard case .item(let item) = try #require(fixture.tree.last) else {
            Issue.record("Expected the new item at the end of the root")
            return
        }
        #expect(item.source.path == "~/Documents/Notes.txt")
        #expect(item.source.bookmark != nil)
        #expect(fixture.editor.targetSelection == [item.id])
        #expect(fixture.undoManager.undoActionName == "Add Item")

        fixture.undoManager.undo()
        #expect(fixture.editor.targetNode(item.id) == nil)
    }

    @Test func dropOfFilesOntoAFolderAddsThemThereAndExpandsIt() async throws {
        let fixture = TargetFixture()
        let folder = try #require(fixture.first(.folder))
        let position = fixture.editor.dropPosition(onto: folder.id)
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.handleTargetDrop([.file(Self.notes)], at: position, services: fixture.services)
        }
        #expect(fixture.editor.targetNode(folder.id)?.children?.last?.displayName == "Notes.txt")
        #expect(fixture.editor.expandedFolderIDs.contains(folder.id))
    }

    @Test func dropOfANodeOntoAnItemMovesItBeforeThatItem() async throws {
        let fixture = TargetFixture()
        let folder = try #require(fixture.first(.folder))
        let ssh = try #require(fixture.tree.last)
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.handleTargetDrop(
                [.node(ssh.id)], at: fixture.editor.dropPosition(onto: folder.id), services: fixture.services)
        }
        #expect(fixture.rootNames == ["Shell"])
        #expect(fixture.editor.targetNode(folder.id)?.children?.last?.id == ssh.id)
    }

    @Test func draggingOneOfSeveralSelectedNodesMovesTheWholeSelection() async throws {
        let fixture = TargetFixture()
        let folder = try #require(fixture.first(.folder))
        let children = try #require(folder.children)
        fixture.editor.targetSelection = Set(children.map(\.id))
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.handleTargetDrop([.node(children[0].id)], at: .root, services: fixture.services)
        }
        #expect(fixture.rootNames == ["Shell", ".ssh", ".zshrc", ".gitconfig"])
        #expect(fixture.editor.targetNode(folder.id)?.children?.isEmpty == true)
    }

    @Test func dropPositionOfARowIsBeforeItAndInsideAFolder() throws {
        let fixture = TargetFixture()
        let folder = try #require(fixture.first(.folder))
        let ssh = try #require(fixture.tree.last)
        #expect(fixture.editor.dropPosition(onto: folder.id) == TreePosition(parent: folder.id))
        #expect(fixture.editor.dropPosition(onto: ssh.id) == TreePosition(parent: nil, index: 1))
    }

    @Test func addSelectedSourcesUsesTheSourceSelection() async throws {
        let fixture = TargetFixture()
        fixture.editor.sourceSelection = [Self.notes, TargetFixture.home.appending(path: "Documents/A.txt")]
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.addSelectedSources(services: fixture.services)
        }
        #expect(fixture.rootNames.suffix(2) == ["A.txt", "Notes.txt"])
    }

    // MARK: Reassign

    @Test func reassignPointsTheItemAtTheNewSourceAndIsUndoable() async throws {
        let fixture = TargetFixture()
        let ssh = try #require(fixture.tree.last)
        fixture.editor.beginReassigning(ssh.id)
        #expect(fixture.editor.reassigningNodeID == ssh.id)
        #expect(fixture.editor.targetSelection == [ssh.id])

        let moved = TargetFixture.home.appending(path: "Archive/ssh")
        fixture.editor.sourceSelection = [moved]
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.reassignToSourceSelection(services: fixture.services)
        }
        guard case .item(let item) = try #require(fixture.editor.targetNode(ssh.id)) else {
            Issue.record("Expected an item")
            return
        }
        #expect(item.source.path == "~/Archive/ssh")
        #expect(item.source.bookmark != nil)
        #expect(item.exclude == ["*.sock"])
        #expect(fixture.editor.reassigningNodeID == nil)

        fixture.undoManager.undo()
        #expect(fixture.editor.targetNode(ssh.id) == ssh)
    }

    @Test func reassignIsNotOfferedForFolders() throws {
        let fixture = TargetFixture()
        let folder = try #require(fixture.first(.folder))
        fixture.editor.beginReassigning(folder.id)
        #expect(fixture.editor.reassigningNodeID == nil)
    }

    @Test func cancellingReassignChangesNothing() throws {
        let fixture = TargetFixture()
        let before = fixture.tree
        let ssh = try #require(fixture.tree.last)
        fixture.editor.beginReassigning(ssh.id)
        fixture.editor.cancelReassigning()
        #expect(fixture.editor.reassigningNodeID == nil)
        #expect(fixture.tree == before)
    }

    @Test func removingTheNodeBeingReassignedEndsReassign() throws {
        let fixture = TargetFixture()
        let ssh = try #require(fixture.tree.last)
        fixture.editor.beginReassigning(ssh.id)
        try fixture.step { () throws(MacselectError) in
            fixture.editor.removeSelectedTargetNodes(using: fixture.services.treeEditor)
        }
        #expect(fixture.editor.reassigningNodeID == nil)
    }

    // MARK: Moved sources

    @Test func acceptingAMovedSourceStoresTheNewPlaceWithABookmarkAndIsUndoable() async throws {
        let fixture = TargetFixture()
        let ssh = try #require(fixture.tree.last)
        let moved = TargetFixture.home.appending(path: "Archive/ssh")
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.acceptMovedSource(of: ssh.id, at: moved, services: fixture.services)
        }
        guard case .item(let item) = try #require(fixture.editor.targetNode(ssh.id)) else {
            Issue.record("Expected an item")
            return
        }
        #expect(item.source.path == "~/Archive/ssh")
        #expect(item.source.bookmark != nil)
        #expect(fixture.undoManager.undoActionName == "Accept New Location")

        fixture.undoManager.undo()
        #expect(fixture.editor.targetNode(ssh.id) == ssh)
    }

    @Test func acceptingAMoveIsIgnoredForFolders() async throws {
        let fixture = TargetFixture()
        let folder = try #require(fixture.first(.folder))
        let before = fixture.tree
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.acceptMovedSource(
                of: folder.id, at: TargetFixture.home.appending(path: "Elsewhere"), services: fixture.services)
        }
        #expect(fixture.tree == before)
    }

    // MARK: Rule suggestion

    @Test func addingAFileOfAFamilyShowsTheSuggestionAndAcceptingReplacesTheItem() async throws {
        let folder = TargetFixture.home.appending(path: "Documents/Enpass Exports")
        let suggestion = RuleSuggestion(
            label: "Newest Enpass export",
            rule: Rule(
                source: SourceRef(path: "~/Documents/Enpass Exports"), patterns: ["Enpass_*.json"],
                selection: .newest(1)),
            matchCount: 2)
        var services = ServiceContainer.preview(collections: [])
        services.ruleSuggester = StubRuleSuggester(suggestion: suggestion)
        let fixture = TargetFixture(BackupCollection(name: "Enpass"), services: services)
        let file = folder.appending(path: "Enpass_2026-11-30.json")
        fixture.editor.sourceLocation = folder
        fixture.editor.sourceContents = [
            FileItem(
                url: folder.appending(path: "Enpass_2026-10-01.json"), name: "Enpass_2026-10-01.json",
                isDirectory: false, size: 10),
            FileItem(url: file, name: "Enpass_2026-11-30.json", isDirectory: false, size: 12),
        ]

        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.addSources([file], at: .root, services: fixture.services)
        }
        #expect(fixture.editor.ruleSuggestion == suggestion)

        try fixture.step { () throws(MacselectError) in
            try fixture.editor.acceptRuleSuggestion(using: fixture.services.treeEditor, home: TargetFixture.home)
        }
        #expect(fixture.tree.count == 1)
        guard case .rule(let rule) = try #require(fixture.tree.first) else {
            Issue.record("Expected the rule to replace the item")
            return
        }
        #expect(rule.label == "Newest Enpass export")
        #expect(fixture.editor.ruleSuggestion == nil)
        #expect(fixture.editor.targetSelection == [rule.id])

        fixture.undoManager.undo()
        #expect(fixture.rootNames == ["Enpass_2026-11-30.json"])
    }

    @Test func addingSeveralFilesClearsTheSuggestion() async throws {
        let fixture = TargetFixture()
        fixture.editor.ruleSuggestion = EditorModel.previewRuleSuggestion
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.addSources(
                [Self.notes, TargetFixture.home.appending(path: "B.txt")], at: .root, services: fixture.services)
        }
        #expect(fixture.editor.ruleSuggestion == nil)
    }

    @Test func dismissingTheSuggestionKeepsTheTree() {
        let fixture = TargetFixture()
        let before = fixture.tree
        fixture.editor.ruleSuggestion = EditorModel.previewRuleSuggestion
        fixture.editor.dismissRuleSuggestion()
        #expect(fixture.editor.ruleSuggestion == nil)
        #expect(fixture.tree == before)
    }
}
