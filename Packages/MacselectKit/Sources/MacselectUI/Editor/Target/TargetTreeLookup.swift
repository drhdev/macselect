import Foundation
import MacselectModel

/// Read-only helpers for finding nodes and positions in a target tree. Edits always go through `TreeEditing`.
nonisolated enum TargetTreeLookup {
    /// Where a node sits: its parent folder (`nil` for the image root) and its index among the siblings.
    struct Location: Hashable, Sendable {
        var parent: NodeID?
        var index: Int
    }

    /// The node with `id` anywhere in the tree.
    static func node(_ id: NodeID, in tree: [TreeNode]) -> TreeNode? {
        for node in tree {
            if node.id == id { return node }
            if let found = node.children.flatMap({ self.node(id, in: $0) }) { return found }
        }
        return nil
    }

    /// The parent and index of the node with `id`.
    static func location(of id: NodeID, in tree: [TreeNode], parent: NodeID? = nil) -> Location? {
        for (index, node) in tree.enumerated() {
            if node.id == id { return Location(parent: parent, index: index) }
            if let children = node.children, let found = location(of: id, in: children, parent: node.id) {
                return found
            }
        }
        return nil
    }

    /// The children of a folder, or the root nodes for `nil`. Returns `nil` when the folder does not exist.
    static func children(of parent: NodeID?, in tree: [TreeNode]) -> [TreeNode]? {
        guard let parent else { return tree }
        return node(parent, in: tree)?.children
    }

    /// All nodes in tree order (depth first).
    static func allNodes(in tree: [TreeNode]) -> [TreeNode] {
        tree.flatMap { [$0] + allNodes(in: $0.children ?? []) }
    }

    /// A comparable form of a file URL: standardized path without trailing slash.
    static func pathKey(_ url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    /// A name not yet used among `siblings` (case-insensitive): `base`, `base 2`, `base 3`, …
    static func uniqueName(_ base: String, among siblings: [TreeNode]) -> String {
        let taken = Set(siblings.map { $0.displayName.lowercased() })
        guard taken.contains(base.lowercased()) else { return base }
        var counter = 2
        while taken.contains("\(base) \(counter)".lowercased()) { counter += 1 }
        return "\(base) \(counter)"
    }
}
