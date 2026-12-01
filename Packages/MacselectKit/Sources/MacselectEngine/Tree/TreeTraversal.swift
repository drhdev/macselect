import MacselectModel

/// Recursive helpers over `[TreeNode]` used by the tree editor and conflict detection.
/// All functions are pure and return new values.
enum TreeTraversal {
    /// Depth-first search for a node.
    static func node(_ id: NodeID, in tree: [TreeNode]) -> TreeNode? {
        for node in tree {
            if node.id == id { return node }
            if let children = node.children, let found = Self.node(id, in: children) { return found }
        }
        return nil
    }

    /// IDs of all nodes in depth-first (document) order.
    static func allIDs(in tree: [TreeNode]) -> [NodeID] {
        tree.flatMap { node in [node.id] + allIDs(in: node.children ?? []) }
    }

    /// The direct children of `parent`; the tree itself for `nil`. `nil` when the parent does not exist.
    static func children(of parent: NodeID?, in tree: [TreeNode]) -> [TreeNode]? {
        guard let parent else { return tree }
        return node(parent, in: tree)?.children
    }

    /// Whether `id` is `ancestor` itself or lies anywhere below it.
    static func isNode(_ id: NodeID, inSubtreeOf ancestor: TreeNode) -> Bool {
        ancestor.id == id || (ancestor.children ?? []).contains { isNode(id, inSubtreeOf: $0) }
    }

    /// Applies `transform` to the node with `id` and keeps everything else.
    static func replacing(
        _ id: NodeID, in tree: [TreeNode], with transform: (TreeNode) -> TreeNode
    ) -> [TreeNode] {
        tree.map { node in
            if node.id == id { return transform(node) }
            guard case .folder(var folder) = node else { return node }
            folder.children = replacing(id, in: folder.children, with: transform)
            return .folder(folder)
        }
    }

    /// Changes the children of `parent` (or the root for `nil`).
    static func modifyingChildren(
        of parent: NodeID?, in tree: [TreeNode], _ change: (inout [TreeNode]) -> Void
    ) -> [TreeNode] {
        guard let parent else {
            var copy = tree
            change(&copy)
            return copy
        }
        return tree.map { node in
            guard case .folder(var folder) = node else { return node }
            if folder.id == parent {
                change(&folder.children)
            } else {
                folder.children = modifyingChildren(of: parent, in: folder.children, change)
            }
            return .folder(folder)
        }
    }

    /// Removes all nodes whose ID is in `ids`, including their subtrees.
    static func removing(_ ids: Set<NodeID>, from tree: [TreeNode]) -> [TreeNode] {
        tree.compactMap { node in
            guard !ids.contains(node.id) else { return nil }
            guard case .folder(var folder) = node else { return node }
            folder.children = removing(ids, from: folder.children)
            return .folder(folder)
        }
    }
}
