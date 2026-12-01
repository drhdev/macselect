import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectEngine

@Suite("TreeEditor")
struct TreeEditorTests {
    let editor = TreeEditor()

    static func item(_ path: String, rename: String? = nil) -> TreeNode {
        .item(ItemNode(source: SourceRef(path: path), rename: rename))
    }

    static func folder(_ name: String, _ children: [TreeNode] = []) -> TreeNode {
        .folder(FolderNode(name: name, children: children))
    }

    static func rule(_ label: String, folder: String) -> TreeNode {
        .rule(RuleNode(label: label, rule: Rule(source: SourceRef(path: folder), patterns: ["*.json"])))
    }

    /// Keys/ (.ssh, pubring.kbx), Licenses/, .zshrc
    static func sampleTree() -> [TreeNode] {
        [
            folder("Keys", [item("~/.ssh"), item("~/.gnupg/pubring.kbx")]),
            folder("Licenses"),
            item("~/.zshrc"),
        ]
    }

    static func names(_ tree: [TreeNode]) -> [String] { tree.map(\.displayName) }

    // MARK: - Insert

    @Test func insertAppendsAtRootByDefault() throws {
        let tree = Self.sampleTree()
        let result = try editor.insert([Self.item("~/.gitconfig")], at: .root, in: tree)
        #expect(Self.names(result) == ["Keys", "Licenses", ".zshrc", ".gitconfig"])
        #expect(Self.names(tree) == ["Keys", "Licenses", ".zshrc"], "the input stays unchanged (undo)")
    }

    @Test func insertAtIndexIntoFolder() throws {
        let tree = Self.sampleTree()
        let result = try editor.insert(
            [Self.item("~/.config/git/config")], at: TreePosition(parent: tree[0].id, index: 1), in: tree)
        #expect(result[0].children.map(Self.names) == [".ssh", "config", "pubring.kbx"])
    }

    @Test(arguments: [-5, 99])
    func insertClampsIndex(index: Int) throws {
        let tree = Self.sampleTree()
        let result = try editor.insert([Self.item("~/a")], at: TreePosition(index: index), in: tree)
        #expect(
            Self.names(result)
                == (index < 0 ? ["a", "Keys", "Licenses", ".zshrc"] : ["Keys", "Licenses", ".zshrc", "a"]))
    }

    @Test func insertIntoItemFails() {
        let tree = Self.sampleTree()
        #expect(throws: MacselectError.self) {
            try editor.insert([Self.item("~/a")], at: TreePosition(parent: tree[2].id), in: tree)
        }
    }

    @Test func insertIntoUnknownParentFails() {
        #expect(throws: MacselectError.self) {
            try editor.insert([Self.item("~/a")], at: TreePosition(parent: NodeID()), in: Self.sampleTree())
        }
    }

    @Test func insertingAnExistingNodeTwiceFails() {
        let tree = Self.sampleTree()
        #expect(throws: MacselectError.self) { try editor.insert([tree[2]], at: .root, in: tree) }
        let nested = tree[0].children?[0]
        #expect(throws: MacselectError.self) { try editor.insert([try #require(nested)], at: .root, in: tree) }
    }

    // MARK: - Create folder

    @Test func createFolderReturnsItsID() throws {
        let (tree, id) = try editor.createFolder(named: "  Password Manager ", at: .root, in: Self.sampleTree())
        let created = try #require(editor.node(id, in: tree))
        #expect(created.displayName == "Password Manager")
        #expect(created.children == [])
    }

    @Test func createFolderReplacesSlash() throws {
        let (tree, id) = try editor.createFolder(named: "Keys/Old", at: .root, in: [])
        #expect(editor.node(id, in: tree)?.displayName == "Keys-Old")
    }

    @Test(arguments: ["", "   ", ".", ".."])
    func createFolderRejectsEmptyNames(name: String) {
        #expect(throws: MacselectError.self) { try editor.createFolder(named: name, at: .root, in: []) }
    }

    // MARK: - Rename

    @Test func renameFolderItemAndRule() throws {
        let rule = Self.rule("Newest export", folder: "~/Documents/Enpass")
        var tree = Self.sampleTree() + [rule]
        tree = try editor.rename(tree[0].id, to: "Schlüssel", in: tree)
        tree = try editor.rename(tree[2].id, to: "zshrc", in: tree)
        tree = try editor.rename(rule.id, to: "Enpass", in: tree)
        #expect(Self.names(tree) == ["Schlüssel", "Licenses", "zshrc", "Enpass"])
        guard case .item(let item) = tree[2] else { Issue.record("expected an item"); return }
        #expect(item.rename == "zshrc")
    }

    @Test func renameItemNestedInFolder() throws {
        let tree = Self.sampleTree()
        let nestedID = try #require(tree[0].children?[1].id)
        let result = try editor.rename(nestedID, to: "keys.kbx", in: tree)
        #expect(result[0].children?[1].displayName == "keys.kbx")
    }

    @Test func renamingItemBackToOriginalNameClearsRename() throws {
        let tree = [Self.item("~/.zshrc", rename: "zshrc")]
        let result = try editor.rename(tree[0].id, to: ".zshrc", in: tree)
        guard case .item(let item) = result[0] else { Issue.record("expected an item"); return }
        #expect(item.rename == nil)
    }

    @Test func renameUnknownNodeFails() {
        #expect(throws: MacselectError.self) { try editor.rename(NodeID(), to: "x", in: Self.sampleTree()) }
    }

    @Test func renameToEmptyNameFails() {
        let tree = Self.sampleTree()
        #expect(throws: MacselectError.invalidTreeEdit(reason: "A name must not be empty.")) {
            try editor.rename(tree[0].id, to: " ", in: tree)
        }
        #expect(throws: MacselectError.invalidTreeEdit(reason: "The entry no longer exists in the target tree.")) {
            try editor.rename(NodeID(), to: "x", in: tree)
        }
    }

    // MARK: - Move

    @Test func moveIntoFolder() throws {
        let tree = Self.sampleTree()
        let result = try editor.move([tree[2].id], to: TreePosition(parent: tree[1].id), in: tree)
        #expect(Self.names(result) == ["Keys", "Licenses"])
        #expect(result[1].children.map(Self.names) == [".zshrc"])
    }

    @Test func moveOutOfFolderToRoot() throws {
        let tree = Self.sampleTree()
        let sshID = try #require(tree[0].children?[0].id)
        let result = try editor.move([sshID], to: TreePosition(index: 0), in: tree)
        #expect(Self.names(result) == [".ssh", "Keys", "Licenses", ".zshrc"])
        #expect(result[1].children.map(Self.names) == ["pubring.kbx"])
    }

    @Test func moveDownWithinSameParentUsesIndexBeforeMove() throws {
        let tree = Self.sampleTree()
        // Like Array.move(fromOffsets: [0], toOffset: 2): Keys lands between Licenses and .zshrc.
        let result = try editor.move([tree[0].id], to: TreePosition(index: 2), in: tree)
        #expect(Self.names(result) == ["Licenses", "Keys", ".zshrc"])
    }

    @Test func moveUpWithinSameParent() throws {
        let tree = Self.sampleTree()
        let result = try editor.move([tree[2].id], to: TreePosition(index: 0), in: tree)
        #expect(Self.names(result) == [".zshrc", "Keys", "Licenses"])
    }

    @Test func moveKeepsTreeOrderOfSelection() throws {
        let tree = Self.sampleTree()
        let result = try editor.move([tree[2].id, tree[0].id], to: TreePosition(parent: tree[1].id), in: tree)
        #expect(result[0].children.map(Self.names) == ["Keys", ".zshrc"])
    }

    @Test func moveFolderWithSelectedChildMovesOnlyTheFolder() throws {
        let tree = Self.sampleTree()
        let sshID = try #require(tree[0].children?[0].id)
        let result = try editor.move([sshID, tree[0].id], to: TreePosition(parent: tree[1].id), in: tree)
        #expect(Self.names(result) == ["Licenses", ".zshrc"])
        #expect(result[0].children?.first?.children.map(Self.names) == [".ssh", "pubring.kbx"])
    }

    @Test func moveFolderIntoItselfFails() throws {
        let inner = Self.folder("Inner")
        let outer = Self.folder("Outer", [inner])
        #expect(throws: MacselectError.self) {
            try editor.move([outer.id], to: TreePosition(parent: outer.id), in: [outer])
        }
        #expect(throws: MacselectError.self) {
            try editor.move([outer.id], to: TreePosition(parent: inner.id), in: [outer])
        }
    }

    @Test func moveUnknownNodeFails() {
        #expect(throws: MacselectError.self) { try editor.move([NodeID()], to: .root, in: Self.sampleTree()) }
    }

    @Test func moveWithoutSelectionKeepsTree() throws {
        let tree = Self.sampleTree()
        #expect(try editor.move([], to: .root, in: tree) == tree)
    }

    // MARK: - Remove

    @Test func removeNestedAndIgnoreUnknown() throws {
        let tree = Self.sampleTree()
        let sshID = try #require(tree[0].children?[0].id)
        let result = editor.remove([sshID, NodeID(), tree[1].id], from: tree)
        #expect(Self.names(result) == ["Keys", ".zshrc"])
        #expect(result[0].children.map(Self.names) == ["pubring.kbx"])
    }

    @Test func removeFolderRemovesContent() throws {
        let tree = Self.sampleTree()
        let sshID = try #require(tree[0].children?[0].id)
        let result = editor.remove([tree[0].id], from: tree)
        #expect(editor.node(sshID, in: result) == nil)
    }

    // MARK: - Reassign

    @Test func reassignItemKeepsRenameAndExclude() throws {
        let original = ItemNode(source: SourceRef(path: "~/old/keys"), exclude: ["*.tmp"], rename: "Keys")
        let tree: [TreeNode] = [Self.folder("Box", [.item(original)])]
        let newSource = SourceRef(path: "~/new/keys")
        let result = try editor.replaceSource(of: original.id, with: newSource, in: tree)
        guard case .item(let item) = editor.node(original.id, in: result) else {
            Issue.record("expected an item")
            return
        }
        #expect(item.source == newSource)
        #expect(item.rename == "Keys")
        #expect(item.exclude == ["*.tmp"])
    }

    @Test func reassignRuleChangesFolderOnly() throws {
        let rule = Self.rule("Export", folder: "~/Old")
        let result = try editor.replaceSource(of: rule.id, with: SourceRef(path: "~/New"), in: [rule])
        guard case .rule(let node) = result[0] else { Issue.record("expected a rule"); return }
        #expect(node.rule.source.path == "~/New")
        #expect(node.rule.patterns == ["*.json"])
        #expect(node.label == "Export")
    }

    @Test func reassignFolderOrUnknownFails() {
        let tree = Self.sampleTree()
        #expect(throws: MacselectError.self) {
            try editor.replaceSource(of: tree[0].id, with: SourceRef(path: "~/x"), in: tree)
        }
        #expect(throws: MacselectError.self) {
            try editor.replaceSource(of: NodeID(), with: SourceRef(path: "~/x"), in: tree)
        }
    }

    // MARK: - Undo

    @Test func editsAreReversibleByKeepingTheOldValue() throws {
        var history: [[TreeNode]] = []
        let original = Self.sampleTree()
        var tree = original
        history.append(tree)
        tree = try editor.createFolder(named: "New", at: .root, in: tree).tree
        history.append(tree)
        tree = try editor.move([tree[2].id], to: TreePosition(parent: tree[3].id), in: tree)
        history.append(tree)
        tree = editor.remove([tree[0].id], from: tree)
        #expect(Self.names(tree) == ["Licenses", "New"])
        // Undo step by step.
        #expect(Self.names(history[2]) == ["Keys", "Licenses", "New"])
        #expect(Self.names(history[1]) == ["Keys", "Licenses", ".zshrc", "New"])
        #expect(history[0] == original)
        #expect(Self.names(original) == ["Keys", "Licenses", ".zshrc"])
    }
}
