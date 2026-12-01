import MacselectModel
import MacselectPorts

/// A simple, unvalidated tree editor for previews. The real one lives in MacselectEngine.
public final class StubTreeEditor: TreeEditing, Sendable {
    public init() {}

    public func insert(_ nodes: [TreeNode], at position: TreePosition, in tree: [TreeNode]) throws(MacselectError)
        -> [TreeNode]
    {
        Self.modifyChildren(of: position.parent, in: tree) { children in
            let index = min(position.index ?? children.count, children.count)
            children.insert(contentsOf: nodes, at: index)
        }
    }

    public func createFolder(named name: String, at position: TreePosition, in tree: [TreeNode])
        throws(MacselectError) -> (tree: [TreeNode], folderID: NodeID)
    {
        let folder = FolderNode(name: name)
        return (try insert([.folder(folder)], at: position, in: tree), folder.id)
    }

    public func rename(_ id: NodeID, to name: String, in tree: [TreeNode]) throws(MacselectError) -> [TreeNode] {
        Self.map(tree) { node in
            guard node.id == id else { return node }
            switch node {
            case .folder(var folder):
                folder.name = name
                return .folder(folder)
            case .item(var item):
                item.rename = name
                return .item(item)
            case .rule(var rule):
                rule.label = name
                return .rule(rule)
            }
        }
    }

    public func move(_ ids: [NodeID], to position: TreePosition, in tree: [TreeNode]) throws(MacselectError)
        -> [TreeNode]
    {
        let moved = ids.compactMap { node($0, in: tree) }
        return try insert(moved, at: position, in: remove(ids, from: tree))
    }

    public func remove(_ ids: [NodeID], from tree: [TreeNode]) -> [TreeNode] {
        tree.compactMap { node in
            guard !ids.contains(node.id) else { return nil }
            guard case .folder(var folder) = node else { return node }
            folder.children = remove(ids, from: folder.children)
            return .folder(folder)
        }
    }

    public func replaceSource(of id: NodeID, with source: SourceRef, in tree: [TreeNode]) throws(MacselectError)
        -> [TreeNode]
    {
        Self.map(tree) { node in
            guard node.id == id, case .item(var item) = node else { return node }
            item.source = source
            return .item(item)
        }
    }

    public func node(_ id: NodeID, in tree: [TreeNode]) -> TreeNode? {
        for node in tree {
            if node.id == id { return node }
            if let found = node.children.flatMap({ self.node(id, in: $0) }) { return found }
        }
        return nil
    }

    public func conflicts(in tree: [TreeNode], layout: Layout) -> [PathConflict] { [] }

    // MARK: - Helpers

    private static func map(_ tree: [TreeNode], _ transform: (TreeNode) -> TreeNode) -> [TreeNode] {
        tree.map { node in
            guard case .folder(var folder) = transform(node) else { return transform(node) }
            folder.children = map(folder.children, transform)
            return .folder(folder)
        }
    }

    private static func modifyChildren(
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
                folder.children = modifyChildren(of: parent, in: folder.children, change)
            }
            return .folder(folder)
        }
    }
}
