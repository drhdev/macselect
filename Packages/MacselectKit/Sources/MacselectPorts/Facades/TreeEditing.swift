import MacselectModel

/// Where nodes go in the target tree.
public struct TreePosition: Hashable, Sendable {
    /// `nil` is the image root.
    public var parent: NodeID?
    /// `nil` appends at the end.
    public var index: Int?

    public init(parent: NodeID? = nil, index: Int? = nil) {
        self.parent = parent
        self.index = index
    }

    public static let root = TreePosition()
}

/// Pure value transformations of the target tree (concept §6.0). Every edit returns a new tree, so the
/// editor can register undo by keeping the old one. Implemented by A2.
public protocol TreeEditing: Sendable {
    func insert(_ nodes: [TreeNode], at position: TreePosition, in tree: [TreeNode]) throws(MacselectError)
        -> [TreeNode]
    func createFolder(named name: String, at position: TreePosition, in tree: [TreeNode]) throws(MacselectError)
        -> (tree: [TreeNode], folderID: NodeID)
    func rename(_ id: NodeID, to name: String, in tree: [TreeNode]) throws(MacselectError) -> [TreeNode]
    func move(_ ids: [NodeID], to position: TreePosition, in tree: [TreeNode]) throws(MacselectError) -> [TreeNode]
    func remove(_ ids: [NodeID], from tree: [TreeNode]) -> [TreeNode]
    /// "Neu zuordnen…": points an item or rule at a new source.
    func replaceSource(of id: NodeID, with source: SourceRef, in tree: [TreeNode]) throws(MacselectError) -> [TreeNode]
    func node(_ id: NodeID, in tree: [TreeNode]) -> TreeNode?
    /// Target paths claimed more than once, with a suggestion like `config (ssh)`.
    func conflicts(in tree: [TreeNode], layout: Layout) -> [PathConflict]
}
