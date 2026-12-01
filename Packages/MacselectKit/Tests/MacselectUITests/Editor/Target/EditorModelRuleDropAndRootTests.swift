import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+DropRules: ⌥-drag creates rules, notice for root files")
struct EditorModelRuleDropAndRootTests {
    private static let downloads = TargetFixture.home.appending(path: "Downloads", directoryHint: .isDirectory)
    private static let notes = TargetFixture.home.appending(path: "Documents/Notes.txt")
    private static let library = TargetFixture.home.appending(path: "Pictures/Photos.photoslibrary")
    private static let hosts = URL(filePath: "/etc/hosts")
    private static let sudoers = URL(filePath: "/etc/sudoers")

    private func makeFixture() async -> TargetFixture {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addFile("/Users/preview/Downloads/Invoice.pdf", size: 10)
        await fileSystem.addFile("/Users/preview/Documents/Notes.txt", size: 10)
        await fileSystem.addFile("/Users/preview/Pictures/Photos.photoslibrary/database.db", size: 10)
        await fileSystem.addFile("/etc/hosts", size: 10, access: .needsRoot)
        await fileSystem.addFile("/etc/sudoers", size: 10, access: .needsRoot)
        var services = ServiceContainer.preview(collections: [SampleCollections.dotfiles])
        services.fileSystem = fileSystem
        return TargetFixture(services: services)
    }

    private func drop(_ urls: [URL], creatingRules: Bool = false, in fixture: TargetFixture) async throws {
        try await fixture.step { () async throws(MacselectError) in
            try await fixture.editor.handleTargetDrop(
                urls.map(TargetDropItem.file), at: .root, services: fixture.services, creatingRules: creatingRules)
        }
    }

    // MARK: ⌥-drag

    @Test func optionDragOfAFolderCreatesARuleFromTheActiveFilter() async throws {
        let fixture = await makeFixture()
        fixture.editor.filterText = ".pdf"
        fixture.editor.sourceFilter.scope = .newest
        fixture.editor.sourceFilter.newestCount = 2
        try await drop([Self.downloads], creatingRules: true, in: fixture)

        guard case .rule(let node) = try #require(fixture.tree.last) else {
            Issue.record("Expected a rule at the end of the root")
            return
        }
        #expect(node.rule.source.path == "~/Downloads")
        #expect(node.rule.patterns == ["*.pdf*"])
        #expect(node.rule.selection == .newest(2))
        #expect(node.label == "*.pdf* in Downloads")
        #expect(fixture.editor.targetSelection == [node.id])
        #expect(fixture.undoManager.undoActionName == "Create Rule")

        fixture.undoManager.undo()
        #expect(fixture.editor.targetNode(node.id) == nil)
    }

    @Test func optionDragWithoutFilterCreatesANewestFileRule() async throws {
        let fixture = await makeFixture()
        try await drop([Self.downloads], creatingRules: true, in: fixture)
        guard case .rule(let node) = try #require(fixture.tree.last) else {
            Issue.record("Expected a rule")
            return
        }
        #expect(node.rule.patterns == ["*"])
        #expect(node.rule.selection == .newest(1))
        #expect(node.label == "Newest file in Downloads")
    }

    @Test func optionDragAddsFilesAndPackagesAsItemsInTheSameUndoStep() async throws {
        let fixture = await makeFixture()
        let before = fixture.tree
        try await drop([Self.downloads, Self.notes, Self.library], creatingRules: true, in: fixture)
        let added = Array(fixture.tree.suffix(3))
        #expect(added.count == 3)
        if case .rule = added[0] {} else { Issue.record("The folder should become a rule") }
        if case .item = added[1] {} else { Issue.record("The file should stay an item") }
        if case .item = added[2] {} else { Issue.record("The package should stay an item") }

        fixture.undoManager.undo()
        #expect(fixture.tree == before)
    }

    @Test func dragWithoutOptionStillAddsTheFolderAsItem() async throws {
        let fixture = await makeFixture()
        try await drop([Self.downloads], in: fixture)
        guard case .item(let item) = try #require(fixture.tree.last) else {
            Issue.record("Expected an item")
            return
        }
        #expect(item.source.path.hasPrefix("~/Downloads"))
    }

    // MARK: Root files

    @Test func droppingARootFileShowsTheNoticeOnce() async throws {
        let fixture = await makeFixture()
        try await drop([Self.hosts, Self.notes], in: fixture)
        #expect(fixture.editor.unapprovedRootFiles?.map(\.lastPathComponent) == ["hosts"])

        // A later drop without root files leaves the notice alone; one with root files replaces it.
        try await drop([Self.downloads], in: fixture)
        #expect(fixture.editor.unapprovedRootFiles?.map(\.lastPathComponent) == ["hosts"])
        try await drop([Self.sudoers], creatingRules: true, in: fixture)
        #expect(fixture.editor.unapprovedRootFiles?.map(\.lastPathComponent) == ["sudoers"])

        fixture.editor.dismissRootFileNotice()
        #expect(fixture.editor.unapprovedRootFiles == nil)
    }

    @Test func readableFilesShowNoNotice() async throws {
        let fixture = await makeFixture()
        try await drop([Self.notes], in: fixture)
        #expect(fixture.editor.unapprovedRootFiles == nil)
    }

    @Test func rootFilesKnownFromTheVisibleFolderAreRecognized() async throws {
        let fixture = await makeFixture()
        let unknown = URL(filePath: "/private/var/root/secret")
        fixture.editor.sourceContents = [
            FileItem(url: unknown, name: "secret", isDirectory: false, size: 1, access: .needsRoot)
        ]
        await fixture.editor.noteRootFiles(among: [unknown], using: fixture.services.fileSystem)
        #expect(fixture.editor.unapprovedRootFiles == [unknown])
    }

    @Test func switchingTheCollectionHidesTheNotice() async throws {
        let fixture = await makeFixture()
        try await drop([Self.hosts], in: fixture)
        #expect(fixture.editor.unapprovedRootFiles != nil)
        fixture.editor.targetCollectionSelectionDidChange()
        #expect(fixture.editor.unapprovedRootFiles == nil)
    }
}
