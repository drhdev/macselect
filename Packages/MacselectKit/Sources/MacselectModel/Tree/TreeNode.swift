/// A node of the image's target tree (right side of the editor, concept §6.0 and §8).
/// Folders are virtual and exist only inside the image.
public enum TreeNode: Hashable, Sendable, Codable, Identifiable {
    case folder(FolderNode)
    case item(ItemNode)
    case rule(RuleNode)

    public var id: NodeID {
        switch self {
        case .folder(let node): node.id
        case .item(let node): node.id
        case .rule(let node): node.id
        }
    }

    /// Name shown in the target tree.
    public var displayName: String {
        switch self {
        case .folder(let node): node.name
        case .item(let node): node.targetName
        case .rule(let node): node.label
        }
    }

    /// Child nodes; empty for items and rules. Convenient for `OutlineGroup`.
    public var children: [TreeNode]? {
        if case .folder(let node) = self { return node.children }
        return nil
    }

    // MARK: Codable

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        let kind: String = try container.decode("kind")
        switch kind {
        case "folder": self = .folder(try FolderNode(from: decoder))
        case "item": self = .item(try ItemNode(from: decoder))
        case "rule": self = .rule(try RuleNode(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: AnyCodingKey("kind"), in: container, debugDescription: "Unknown node kind \(kind)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        switch self {
        case .folder(let node):
            try container.encode("folder", for: "kind")
            try node.encode(to: encoder)
        case .item(let node):
            try container.encode("item", for: "kind")
            try node.encode(to: encoder)
        case .rule(let node):
            try container.encode("rule", for: "kind")
            try node.encode(to: encoder)
        }
    }
}

/// A virtual folder inside the image.
public struct FolderNode: Hashable, Sendable, Codable {
    public var id: NodeID
    public var name: String
    public var children: [TreeNode]

    public init(id: NodeID = NodeID(), name: String, children: [TreeNode] = []) {
        self.id = id
        self.name = name
        self.children = children
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decodeIfPresent("id") ?? NodeID()
        name = try container.decode("name")
        children = try container.decodeIfPresent("children") ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(id, for: "id")
        try container.encode(name, for: "name")
        try container.encode(children, for: "children")
    }
}

/// A fixed file or folder from the Mac.
public struct ItemNode: Hashable, Sendable, Codable {
    public var id: NodeID
    public var source: SourceRef
    /// Only for folders: patterns to skip.
    public var exclude: [ExcludePattern]
    /// Name inside the image; `nil` keeps the original name.
    public var rename: String?

    public init(id: NodeID = NodeID(), source: SourceRef, exclude: [ExcludePattern] = [], rename: String? = nil) {
        self.id = id
        self.source = source
        self.exclude = exclude
        self.rename = rename
    }

    /// The name this item gets inside the image.
    public var targetName: String { rename ?? source.displayName }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decodeIfPresent("id") ?? NodeID()
        source = try container.decode("source")
        exclude = try container.decodeIfPresent("exclude") ?? []
        rename = try container.decodeIfPresent("rename")
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(id, for: "id")
        try container.encode(source, for: "source")
        if !exclude.isEmpty { try container.encode(exclude, for: "exclude") }
        try container.encodeIfPresent(rename, for: "rename")
    }
}

/// A rule placed in the target tree. Its matches land in the node's parent folder.
public struct RuleNode: Hashable, Sendable, Codable {
    public var id: NodeID
    public var label: String
    public var rule: Rule

    public init(id: NodeID = NodeID(), label: String, rule: Rule) {
        self.id = id
        self.label = label
        self.rule = rule
    }

    // The rule's fields are stored flat next to id and label (concept §8).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        id = try container.decodeIfPresent("id") ?? NodeID()
        rule = try Rule(from: decoder)
        label = try container.decodeIfPresent("label") ?? rule.source.displayName
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(id, for: "id")
        try container.encode(label, for: "label")
        try rule.encode(to: encoder)
    }
}
