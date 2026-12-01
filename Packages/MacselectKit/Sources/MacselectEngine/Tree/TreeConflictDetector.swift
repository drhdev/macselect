import Foundation
import MacselectModel

/// Finds target paths that more than one node of the tree claims (concept §6.0), e.g. two `config` files in
/// the same folder, and suggests a free name like `config (ssh)` derived from the source folder.
///
/// - Folders and items claim their path in the image. Rules claim nothing here, because their matches are
///   only known after resolving; the resolver reports those conflicts.
/// - Names are compared the way the image's APFS volume does: case-insensitive and Unicode-normalized.
/// - With `Layout.RootDrop.originalPath`, items at the root claim their original path (with `~` as stored,
///   since only the resolver knows the home folder). An item inside another root item's folder then claims
///   the same file twice unless it was renamed.
struct TreeConflictDetector {
    let layout: Layout

    private struct Claim {
        var components: [String]
        var nodeID: NodeID
        var source: SourceRef?
        /// Whether the item keeps its original name.
        var keepsOriginalName: Bool
        var isRootItem: Bool

        var path: String { components.joined(separator: "/") }
        var key: String { TreeConflictDetector.key(for: components) }
    }

    func conflicts(in tree: [TreeNode]) -> [PathConflict] {
        var claims: [Claim] = []
        collectClaims(in: tree, parent: [], into: &claims)

        var taken = Set(claims.map(\.key))
        var conflicts: [PathConflict] = []

        // Exact duplicates.
        var groups: [String: [Claim]] = [:]
        var order: [String] = []
        for claim in claims {
            if groups[claim.key] == nil { order.append(claim.key) }
            groups[claim.key, default: []].append(claim)
        }
        for key in order {
            guard let group = groups[key], group.count > 1 else { continue }
            let suggestion = suggestedName(for: group[1], taken: &taken)
            conflicts.append(
                PathConflict(targetPath: group[0].path, nodeIDs: group.map(\.nodeID), suggestedName: suggestion))
        }

        // A root item inside another root item's folder (only possible with the original-path layout).
        if layout.rootDrop == .originalPath {
            let rootItems = claims.filter(\.isRootItem)
            for inner in rootItems where inner.keepsOriginalName {
                guard
                    let outer = rootItems.first(where: { outer in
                        outer.nodeID != inner.nodeID && inner.key.hasPrefix(outer.key + "/")
                    })
                else { continue }
                let suggestion = suggestedName(for: inner, taken: &taken)
                conflicts.append(
                    PathConflict(
                        targetPath: inner.path, nodeIDs: [outer.nodeID, inner.nodeID], suggestedName: suggestion))
            }
        }

        return conflicts.sorted { $0.targetPath.localizedStandardCompare($1.targetPath) == .orderedAscending }
    }

    // MARK: - Claims

    private func collectClaims(in nodes: [TreeNode], parent: [String], into claims: inout [Claim]) {
        for node in nodes {
            switch node {
            case .folder(let folder):
                let components = parent + [folder.name]
                claims.append(
                    Claim(
                        components: components, nodeID: folder.id, source: nil, keepsOriginalName: true,
                        isRootItem: false))
                collectClaims(in: folder.children, parent: components, into: &claims)
            case .item(let item):
                let keepsName = item.rename == nil || item.rename == item.source.displayName
                let isRootItem = parent.isEmpty && layout.rootDrop == .originalPath
                let folder = isRootItem ? Array(Self.components(of: item.source.path).dropLast()) : parent
                claims.append(
                    Claim(
                        components: folder + [item.targetName], nodeID: item.id, source: item.source,
                        keepsOriginalName: keepsName, isRootItem: isRootItem))
            case .rule:
                continue
            }
        }
    }

    // MARK: - Suggestions

    /// `name (hint).ext` with the source's parent folder as hint, otherwise `name (2).ext`, `name (3).ext`, …
    /// Never returns a name that is already used in the same folder.
    private func suggestedName(for claim: Claim, taken: inout Set<String>) -> String {
        let name = claim.components.last ?? ""
        let parent = Array(claim.components.dropLast())
        let (stem, fileExtension) = Self.split(name, isFile: claim.source != nil)
        if let hint = claim.source.flatMap(Self.hint(for:)) {
            let candidate = "\(stem) (\(hint))\(fileExtension)"
            if taken.insert(Self.key(for: parent + [candidate])).inserted { return candidate }
        }
        var counter = 2
        while true {
            let candidate = "\(stem) (\(counter))\(fileExtension)"
            if taken.insert(Self.key(for: parent + [candidate])).inserted { return candidate }
            counter += 1
        }
    }

    /// The source's parent folder without leading dots, e.g. `ssh` for `~/.ssh/config`.
    private static func hint(for source: SourceRef) -> String? {
        let components = components(of: source.path)
        guard components.count >= 2 else { return nil }
        let folder = components[components.count - 2]
        let trimmed = String(folder.drop { $0 == "." })
        guard !trimmed.isEmpty, trimmed != "~" else { return nil }
        return trimmed
    }

    /// Splits `config.json` into `config` and `.json`. Folders and names starting with a dot keep their name.
    private static func split(_ name: String, isFile: Bool) -> (stem: String, fileExtension: String) {
        guard isFile, let dot = name.lastIndex(of: "."), dot != name.startIndex, name.index(after: dot) != name.endIndex
        else { return (name, "") }
        return (String(name[..<dot]), String(name[dot...]))
    }

    private static func components(of path: String) -> [String] {
        path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    }

    private static func key(for components: [String]) -> String {
        components.joined(separator: "/").precomposedStringWithCanonicalMapping.lowercased()
    }
}
