import Foundation
import MacselectModel

/// Which source entries are already in the collection (concept §6.0: ● for included entries,
/// a smaller mark for folders that contain some). Built once per change of the tree or resolution,
/// never in `body`.
nonisolated struct SourceMarks: Hashable, Sendable {
    /// How an entry relates to the collection.
    enum Mark: Hashable, Sendable {
        case none
        /// The entry itself, or a folder above it, is in the collection.
        case included
        /// A folder containing included entries or the folder of a rule.
        case containsIncluded
    }

    private(set) var includedKeys: Set<String> = []
    private(set) var containingKeys: Set<String> = []

    init() {}

    /// - Parameters:
    ///   - tree: the collection's target tree.
    ///   - resolved: the latest resolution, adding the current rule matches.
    ///   - home: the user's home folder, to expand `~`.
    init(tree: [TreeNode], resolved: ResolvedCollection?, home: URL) {
        var included: Set<String> = []
        var ruleFolders: Set<String> = []
        Self.collect(tree, home: home, included: &included, ruleFolders: &ruleFolders)
        for entry in resolved?.entries ?? [] where entry.status.isIncluded {
            included.insert(SourcePath.key(entry.sourceURL))
        }
        var containing = ruleFolders
        for key in included.union(ruleFolders) {
            for ancestor in SourcePath.ancestorKeys(of: key) {
                containing.insert(ancestor)
            }
        }
        includedKeys = included
        containingKeys = containing.subtracting(included)
    }

    /// The mark for one source entry.
    func mark(for url: URL) -> Mark {
        let key = SourcePath.key(url)
        if includedKeys.contains(key) { return .included }
        if SourcePath.ancestorKeys(of: key).contains(where: includedKeys.contains) { return .included }
        if containingKeys.contains(key) { return .containsIncluded }
        return .none
    }

    private static func collect(
        _ nodes: [TreeNode], home: URL, included: inout Set<String>, ruleFolders: inout Set<String>
    ) {
        for node in nodes {
            switch node {
            case .folder(let folder):
                collect(folder.children, home: home, included: &included, ruleFolders: &ruleFolders)
            case .item(let item):
                included.insert(SourcePath.key(item.source.resolvedURL(home: home)))
            case .rule(let rule):
                ruleFolders.insert(SourcePath.key(rule.rule.source.resolvedURL(home: home)))
            }
        }
    }
}
