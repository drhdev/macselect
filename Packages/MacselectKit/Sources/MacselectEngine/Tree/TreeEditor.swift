import Foundation
import MacselectModel
import MacselectPorts

/// The real tree editor (concept §6.0). Every edit is a pure value transformation: the input tree is never
/// changed, the result is a new tree. The editor registers undo by keeping the previous value.
public struct TreeEditor: TreeEditing {
    public init() {}

    // MARK: - Adding

    /// Inserts `nodes` below `position.parent` at `position.index` (clamped; `nil` appends).
    /// Fails when the parent is missing or not a folder, or when a node ID is already in the tree.
    public func insert(_ nodes: [TreeNode], at position: TreePosition, in tree: [TreeNode]) throws(MacselectError)
        -> [TreeNode]
    {
        try validateParent(position.parent, in: tree)
        var knownIDs = Set(TreeTraversal.allIDs(in: tree))
        for node in nodes {
            for id in TreeTraversal.allIDs(in: [node]) {
                guard knownIDs.insert(id).inserted else {
                    throw TreeEditFailure.duplicateNodeID(name: node.displayName).error
                }
            }
        }
        return TreeTraversal.modifyingChildren(of: position.parent, in: tree) { children in
            children.insert(contentsOf: nodes, at: Self.clampedIndex(position.index, count: children.count))
        }
    }

    /// Creates an empty virtual folder. The name is cleaned up like a rename (see `rename(_:to:in:)`).
    public func createFolder(named name: String, at position: TreePosition, in tree: [TreeNode])
        throws(MacselectError) -> (tree: [TreeNode], folderID: NodeID)
    {
        let folder = FolderNode(name: try Self.normalizedName(name))
        return (try insert([.folder(folder)], at: position, in: tree), folder.id)
    }

    // MARK: - Changing

    /// Renames a node. Surrounding white space is removed and `/` becomes `-`, because neither is usable in
    /// a file name inside the image. For items, the original name clears the rename again.
    public func rename(_ id: NodeID, to name: String, in tree: [TreeNode]) throws(MacselectError) -> [TreeNode] {
        let newName = try Self.normalizedName(name)
        guard TreeTraversal.node(id, in: tree) != nil else { throw TreeEditFailure.nodeNotFound.error }
        return TreeTraversal.replacing(id, in: tree) { node in
            switch node {
            case .folder(var folder):
                folder.name = newName
                return .folder(folder)
            case .item(var item):
                item.rename = newName == item.source.displayName ? nil : newName
                return .item(item)
            case .rule(var rule):
                rule.label = newName
                return .rule(rule)
            }
        }
    }

    /// Moves nodes to a new position, keeping their order in the tree. `position.index` refers to the target
    /// folder's children *before* the move (like `Array.move(fromOffsets:toOffset:)`). When a folder and
    /// something inside it are both selected, only the folder moves (its content comes along).
    public func move(_ ids: [NodeID], to position: TreePosition, in tree: [TreeNode]) throws(MacselectError)
        -> [TreeNode]
    {
        guard !ids.isEmpty else { return tree }
        let requested = Set(ids)
        for id in requested where TreeTraversal.node(id, in: tree) == nil {
            throw TreeEditFailure.nodeNotFound.error
        }
        let destinationChildren = try validateParent(position.parent, in: tree)
        let moving = Self.topLevelNodes(of: requested, in: tree)
        if let parent = position.parent,
            let culprit = moving.first(where: { TreeTraversal.isNode(parent, inSubtreeOf: $0) })
        {
            throw TreeEditFailure.moveIntoOwnDescendant(name: culprit.displayName).error
        }
        let movingIDs = Set(moving.map(\.id))
        var index: Int?
        if let requestedIndex = position.index {
            let clamped = Self.clampedIndex(requestedIndex, count: destinationChildren.count)
            index = clamped - destinationChildren[..<clamped].count { movingIDs.contains($0.id) }
        }
        let remaining = TreeTraversal.removing(movingIDs, from: tree)
        return TreeTraversal.modifyingChildren(of: position.parent, in: remaining) { children in
            children.insert(contentsOf: moving, at: Self.clampedIndex(index, count: children.count))
        }
    }

    /// Removes nodes and everything inside them. Unknown IDs are ignored.
    public func remove(_ ids: [NodeID], from tree: [TreeNode]) -> [TreeNode] {
        TreeTraversal.removing(Set(ids), from: tree)
    }

    /// "Reassign…": points an item or a rule at a new source. A renamed item keeps its name in the image;
    /// rule settings and exclude patterns stay as they are.
    public func replaceSource(of id: NodeID, with source: SourceRef, in tree: [TreeNode]) throws(MacselectError)
        -> [TreeNode]
    {
        guard let node = TreeTraversal.node(id, in: tree) else { throw TreeEditFailure.nodeNotFound.error }
        if case .folder(let folder) = node { throw TreeEditFailure.folderHasNoSource(name: folder.name).error }
        return TreeTraversal.replacing(id, in: tree) { node in
            switch node {
            case .folder:
                return node
            case .item(var item):
                item.source = source
                return .item(item)
            case .rule(var rule):
                rule.rule.source = source
                return .rule(rule)
            }
        }
    }

    // MARK: - Reading

    /// The node with `id` anywhere in the tree.
    public func node(_ id: NodeID, in tree: [TreeNode]) -> TreeNode? {
        TreeTraversal.node(id, in: tree)
    }

    /// Target paths claimed more than once, with a suggested new name (see `TreeConflictDetector`).
    public func conflicts(in tree: [TreeNode], layout: Layout) -> [PathConflict] {
        TreeConflictDetector(layout: layout).conflicts(in: tree)
    }

    // MARK: - Helpers

    /// Returns the children of the target folder; throws when it is missing or not a folder.
    @discardableResult
    private func validateParent(_ parent: NodeID?, in tree: [TreeNode]) throws(MacselectError) -> [TreeNode] {
        guard let parent else { return tree }
        guard let node = TreeTraversal.node(parent, in: tree) else { throw TreeEditFailure.parentNotFound.error }
        guard case .folder(let folder) = node else {
            throw TreeEditFailure.parentIsNotAFolder(name: node.displayName).error
        }
        return folder.children
    }

    /// The selected nodes that have no selected ancestor, in tree order.
    private static func topLevelNodes(of ids: Set<NodeID>, in tree: [TreeNode]) -> [TreeNode] {
        tree.flatMap { node in
            ids.contains(node.id) ? [node] : topLevelNodes(of: ids, in: node.children ?? [])
        }
    }

    private static func clampedIndex(_ index: Int?, count: Int) -> Int {
        guard let index else { return count }
        return min(max(index, 0), count)
    }

    static func normalizedName(_ name: String) throws(MacselectError) -> String {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacing("/", with: "-")
            .filter { $0 != "\0" }
        guard !cleaned.isEmpty, cleaned != ".", cleaned != ".." else { throw TreeEditFailure.emptyName.error }
        return cleaned
    }
}
