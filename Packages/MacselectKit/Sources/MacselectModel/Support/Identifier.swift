import Foundation

/// A type-safe UUID wrapper. The phantom `Tag` keeps identifiers of different entities apart.
public struct Identifier<Tag>: Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: UUID

    public init(_ rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }

    public init?(string: String) {
        guard let uuid = UUID(uuidString: string) else { return nil }
        self.rawValue = uuid
    }

    public var description: String { rawValue.uuidString }

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public enum CollectionTag {}
public enum NodeTag {}
public enum DestinationTag {}
public enum RunTag {}

/// Identifies a collection across renames and exports.
public typealias CollectionID = Identifier<CollectionTag>
/// Identifies a node in a collection's target tree. Stable across edits, used for undo and highlighting.
public typealias NodeID = Identifier<NodeTag>
/// Identifies a destination within a collection.
public typealias DestinationID = Identifier<DestinationTag>
/// Identifies a single run.
public typealias RunID = Identifier<RunTag>
