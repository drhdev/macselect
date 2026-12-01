import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectEngine

@Suite("TreeEditor conflicts")
struct TreeConflictTests {
    let editor = TreeEditor()

    static func item(_ path: String, rename: String? = nil) -> TreeNode {
        TreeEditorTests.item(path, rename: rename)
    }

    static func folder(_ name: String, _ children: [TreeNode] = []) -> TreeNode {
        TreeEditorTests.folder(name, children)
    }

    @Test func noConflictsInDistinctTree() {
        #expect(editor.conflicts(in: TreeEditorTests.sampleTree(), layout: Layout()).isEmpty)
    }

    @Test func twoConfigFilesInOneFolderSuggestSourceFolder() throws {
        let git = Self.item("~/.config/git/config")
        let ssh = Self.item("~/.ssh/config")
        let keys = Self.folder("Keys", [git, ssh])
        let conflicts = editor.conflicts(in: [keys], layout: Layout())
        let conflict = try #require(conflicts.first)
        #expect(conflicts.count == 1)
        #expect(conflict.targetPath == "Keys/config")
        #expect(conflict.nodeIDs == [git.id, ssh.id])
        #expect(conflict.suggestedName == "config (ssh)")
    }

    @Test func suggestionKeepsExtension() throws {
        let tree = [Self.item("~/A/settings.json"), Self.item("~/Library/App/settings.json")]
        let conflict = try #require(editor.conflicts(in: tree, layout: Layout()).first)
        #expect(conflict.suggestedName == "settings (App).json")
    }

    @Test func namesCompareCaseInsensitiveAndNormalized() throws {
        let tree = [Self.item("~/a/Notes.txt"), Self.item("~/b/notes.TXT"), Self.item("~/c/Re\u{301}sume\u{301}")]
        let more = tree + [Self.item("~/d/Résumé")]
        let conflicts = editor.conflicts(in: more, layout: Layout())
        #expect(conflicts.map(\.targetPath) == ["Notes.txt", "Re\u{301}sume\u{301}"])
    }

    @Test func folderAndItemWithSameNameConflict() throws {
        let virtual = Self.folder(".ssh")
        let item = Self.item("~/.ssh")
        let conflict = try #require(editor.conflicts(in: [virtual, item], layout: Layout()).first)
        #expect(conflict.nodeIDs == [virtual.id, item.id])
        #expect(conflict.suggestedName == ".ssh (2)", "no parent folder hint for a home folder item")
    }

    @Test func sameNameInDifferentFoldersIsFine() {
        let tree = [Self.folder("A", [Self.item("~/x/config")]), Self.folder("B", [Self.item("~/y/config")])]
        #expect(editor.conflicts(in: tree, layout: Layout()).isEmpty)
    }

    @Test func renameResolvesConflict() throws {
        let tree = [Self.item("~/.config/git/config"), Self.item("~/.ssh/config")]
        let conflict = try #require(editor.conflicts(in: tree, layout: Layout()).first)
        let renamed = try editor.rename(tree[1].id, to: conflict.suggestedName, in: tree)
        #expect(editor.conflicts(in: renamed, layout: Layout()).isEmpty)
    }

    @Test func suggestionAvoidsTakenNames() throws {
        let tree = [
            Self.item("~/.config/git/config"), Self.item("~/.ssh/config"), Self.item("~/z/x", rename: "config (ssh)"),
        ]
        let conflict = try #require(editor.conflicts(in: tree, layout: Layout()).first)
        #expect(conflict.suggestedName == "config (2)")
    }

    @Test func threeClaimsAreOneConflict() throws {
        let tree = [Self.folder("Box"), Self.folder("box"), Self.folder("BOX")]
        let conflicts = editor.conflicts(in: tree, layout: Layout())
        #expect(conflicts.count == 1)
        #expect(conflicts.first?.nodeIDs.count == 3)
        #expect(conflicts.first?.suggestedName == "box (2)")
    }

    @Test func rulesClaimNoStaticPath() {
        let rule = TreeEditorTests.rule("config", folder: "~/x")
        #expect(editor.conflicts(in: [rule, Self.item("~/y/config")], layout: Layout()).isEmpty)
    }

    @Test func conflictsAreSortedByPath() {
        let tree = [Self.item("~/a/zeta"), Self.item("~/b/zeta"), Self.item("~/a/alpha"), Self.item("~/b/alpha")]
        #expect(editor.conflicts(in: tree, layout: Layout()).map(\.targetPath) == ["alpha", "zeta"])
    }

    // MARK: - Original path layout

    @Test func originalPathLayoutSeparatesSameNames() {
        let tree = [Self.item("~/.config/git/config"), Self.item("~/.ssh/config")]
        #expect(editor.conflicts(in: tree, layout: Layout(rootDrop: .originalPath)).isEmpty)
        #expect(editor.conflicts(in: tree, layout: Layout(rootDrop: .flat)).count == 1)
    }

    @Test func originalPathLayoutDetectsItemInsideRootFolderItem() throws {
        let folder = Self.item("~/.ssh")
        let file = Self.item("~/.ssh/config")
        let conflict = try #require(
            editor.conflicts(in: [folder, file], layout: Layout(rootDrop: .originalPath)).first)
        #expect(conflict.targetPath == "~/.ssh/config")
        #expect(conflict.nodeIDs == [folder.id, file.id])
        #expect(conflict.suggestedName == "config (ssh)")
        #expect(editor.conflicts(in: [folder, file], layout: Layout(rootDrop: .flat)).isEmpty)
    }

    @Test func originalPathOverlapDisappearsAfterRename() throws {
        let tree = [Self.item("~/.ssh"), Self.item("~/.ssh/config", rename: "config (ssh)")]
        #expect(editor.conflicts(in: tree, layout: Layout(rootDrop: .originalPath)).isEmpty)
    }

    @Test func originalPathAppliesOnlyAtRoot() {
        let tree = [Self.folder("Keys", [Self.item("~/a/config"), Self.item("~/b/config")])]
        #expect(editor.conflicts(in: tree, layout: Layout(rootDrop: .originalPath)).count == 1)
    }
}
