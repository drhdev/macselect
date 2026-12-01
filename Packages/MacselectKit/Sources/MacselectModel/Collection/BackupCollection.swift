/// A named collection of files, folders and rules plus how and where it is backed up (concept §4.1, §8).
///
/// Named `BackupCollection` instead of `Collection` to avoid shadowing `Swift.Collection` (decision E3).
public struct BackupCollection: Hashable, Sendable, Codable, Identifiable {
    /// Schema version written by this build.
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var id: CollectionID
    public var name: String
    /// SF Symbol name.
    public var symbol: String
    public var color: CollectionColor
    public var layout: Layout
    public var tree: [TreeNode]
    public var action: Action
    public var destinations: [Destination]
    public var triggers: [Trigger]
    /// Folder the source browser showed last, so the editor reopens there.
    public var lastSourceLocation: SourceRef?

    public init(
        id: CollectionID = CollectionID(),
        name: String,
        symbol: String = "archivebox",
        color: CollectionColor = .blue,
        layout: Layout = Layout(),
        tree: [TreeNode] = [],
        action: Action = Action(),
        destinations: [Destination] = [],
        triggers: [Trigger] = [.manual],
        lastSourceLocation: SourceRef? = nil
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = id
        self.name = name
        self.symbol = symbol
        self.color = color
        self.layout = layout
        self.tree = tree
        self.action = action
        self.destinations = destinations
        self.triggers = triggers
        self.lastSourceLocation = lastSourceLocation
    }

    // MARK: Codable

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        let version: Int = try container.decodeIfPresent("schemaVersion") ?? 1
        guard version <= Self.currentSchemaVersion else {
            throw DecodingError.dataCorruptedError(
                forKey: AnyCodingKey("schemaVersion"), in: container,
                debugDescription: "Schema version \(version) is newer than \(Self.currentSchemaVersion)")
        }
        schemaVersion = Self.currentSchemaVersion
        id = try container.decode("id")
        name = try container.decode("name")
        symbol = try container.decodeIfPresent("symbol") ?? "archivebox"
        color = try container.decodeIfPresent("color") ?? .blue
        layout = try container.decodeIfPresent("layout") ?? Layout()
        tree = try container.decodeIfPresent("tree") ?? []
        action = try container.decodeIfPresent("action") ?? Action()
        destinations = try container.decodeIfPresent("destinations") ?? []
        triggers = try container.decodeIfPresent("triggers") ?? [.manual]
        lastSourceLocation = try container.decodeIfPresent("lastSourceLocation")
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(schemaVersion, for: "schemaVersion")
        try container.encode(id, for: "id")
        try container.encode(name, for: "name")
        try container.encode(symbol, for: "symbol")
        try container.encode(color, for: "color")
        try container.encode(layout, for: "layout")
        try container.encode(tree, for: "tree")
        try container.encode(action, for: "action")
        try container.encode(destinations, for: "destinations")
        try container.encode(triggers, for: "triggers")
        try container.encodeIfPresent(lastSourceLocation, for: "lastSourceLocation")
    }
}
