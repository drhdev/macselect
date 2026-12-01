import Foundation
import MacselectModel
import MacselectPorts

/// Returns a prepared resolution, or derives a flat one from the tree's items. For previews and UI tests.
public final class StubCollectionResolver: CollectionResolving, Sendable {
    private let fixed: ResolvedCollection?
    private let error: MacselectError?

    public init(result: ResolvedCollection? = nil, error: MacselectError? = nil) {
        fixed = result
        self.error = error
    }

    public func resolve(_ collection: BackupCollection) async throws(MacselectError) -> ResolvedCollection {
        if let error { throw error }
        if let fixed { return fixed }
        var entries: [ResolvedEntry] = []
        Self.collect(collection.tree, prefix: "", into: &entries)
        return ResolvedCollection(collectionID: collection.id, resolvedAt: .now, entries: entries)
    }

    private static func collect(_ nodes: [TreeNode], prefix: String, into entries: inout [ResolvedEntry]) {
        for node in nodes {
            switch node {
            case .folder(let folder):
                collect(folder.children, prefix: prefix + folder.name + "/", into: &entries)
            case .item(let item):
                entries.append(
                    ResolvedEntry(
                        nodeID: item.id, sourceURL: URL(filePath: item.source.path),
                        targetPath: prefix + item.targetName, isDirectory: false, size: 1_000_000,
                        modificationDate: nil, status: .ok))
            case .rule:
                continue
            }
        }
    }
}

/// Suggests nothing unless configured.
public final class StubRuleSuggester: RuleSuggesting, Sendable {
    private let fixed: RuleSuggestion?

    public init(suggestion: RuleSuggestion? = nil) {
        fixed = suggestion
    }

    public func suggestion(for file: FileItem, siblings: [FileItem], home: URL) -> RuleSuggestion? { fixed }
}
