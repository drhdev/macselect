import MacselectModel

// MARK: - Source references

extension BackupCollection {
    /// Returns a copy in which every `SourceRef` (tree items, rules, local destinations,
    /// last browser location) is replaced by `transform`.
    func mappingSourceReferences(_ transform: (SourceRef) -> SourceRef) -> BackupCollection {
        var copy = self
        copy.tree = tree.map { $0.mappingSourceReferences(transform) }
        copy.destinations = destinations.map { destination in
            var destination = destination
            if case .localFolder(let reference) = destination.kind {
                destination.kind = .localFolder(transform(reference))
            }
            return destination
        }
        copy.lastSourceLocation = lastSourceLocation.map(transform)
        return copy
    }
}

extension TreeNode {
    fileprivate func mappingSourceReferences(_ transform: (SourceRef) -> SourceRef) -> TreeNode {
        switch self {
        case .folder(var node):
            node.children = node.children.map { $0.mappingSourceReferences(transform) }
            return .folder(node)
        case .item(var node):
            node.source = transform(node.source)
            return .item(node)
        case .rule(var node):
            node.rule.source = transform(node.rule.source)
            return .rule(node)
        }
    }
}
