import Foundation

/// One concrete file or folder a run would copy, with its place inside the image.
public struct ResolvedEntry: Hashable, Sendable, Codable, Identifiable {
    public var id: String { targetPath }
    /// The tree node this entry came from.
    public var nodeID: NodeID
    public var sourceURL: URL
    /// Path relative to the image root, using `/` separators.
    public var targetPath: String
    public var isDirectory: Bool
    public var size: Int64
    public var modificationDate: Date?
    public var status: EntryStatus

    public init(
        nodeID: NodeID,
        sourceURL: URL,
        targetPath: String,
        isDirectory: Bool,
        size: Int64,
        modificationDate: Date?,
        status: EntryStatus
    ) {
        self.nodeID = nodeID
        self.sourceURL = sourceURL
        self.targetPath = targetPath
        self.isDirectory = isDirectory
        self.size = size
        self.modificationDate = modificationDate
        self.status = status
    }
}

/// A problem attached to a tree node, e.g. a rule without matches or a stale export.
public struct NodeIssue: Hashable, Sendable, Codable {
    public var nodeID: NodeID
    public var status: EntryStatus
    /// Path the issue refers to, abbreviated with `~`.
    public var path: String

    public init(nodeID: NodeID, status: EntryStatus, path: String) {
        self.nodeID = nodeID
        self.status = status
        self.path = path
    }
}

/// A target path claimed by more than one entry (concept §6.0), with a suggested alternative name.
public struct PathConflict: Hashable, Sendable, Codable {
    public var targetPath: String
    public var nodeIDs: [NodeID]
    public var suggestedName: String

    public init(targetPath: String, nodeIDs: [NodeID], suggestedName: String) {
        self.targetPath = targetPath
        self.nodeIDs = nodeIDs
        self.suggestedName = suggestedName
    }
}
