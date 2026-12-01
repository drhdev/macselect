import CoreTransferable
import Foundation
import MacselectModel

/// What can be dropped onto the target tree: a node dragged inside the tree, or a file or folder dragged from
/// the source pane or the Finder.
nonisolated enum TargetDropItem: Hashable, Sendable, Transferable {
    case node(NodeID)
    case file(URL)

    /// Prefix of the text representation of a dragged node; other text is not accepted.
    static let nodeTokenPrefix = "local.macselect.node:"

    var nodeID: NodeID? {
        if case .node(let id) = self { return id }
        return nil
    }

    var fileURL: URL? {
        if case .file(let url) = self { return url }
        return nil
    }

    /// Parses the text representation of a dragged node.
    init(token: String) throws(TransferError) {
        guard token.hasPrefix(Self.nodeTokenPrefix),
            let id = NodeID(string: String(token.dropFirst(Self.nodeTokenPrefix.count)))
        else { throw TransferError.unsupported }
        self = .node(id)
    }

    /// Accepts file URLs; a node token that arrived as URL is turned back into a node.
    init(url: URL) throws(TransferError) {
        if url.isFileURL {
            self = .file(url)
        } else {
            try self.init(token: url.absoluteString)
        }
    }

    var token: String {
        switch self {
        case .node(let id): Self.nodeTokenPrefix + id.description
        case .file(let url): url.absoluteString
        }
    }

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(
            exporting: { (item: TargetDropItem) in item.fileURL ?? URL(filePath: "/") },
            importing: { (url: URL) in try TargetDropItem(url: url) }
        )
        .exportingCondition { $0.fileURL != nil }
        ProxyRepresentation(
            exporting: { (item: TargetDropItem) in item.token },
            importing: { (token: String) in try TargetDropItem(token: token) })
    }

    /// Errors while importing a drop.
    enum TransferError: Error {
        case unsupported
    }
}
