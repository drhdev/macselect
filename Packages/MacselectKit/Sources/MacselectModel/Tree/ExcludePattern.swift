/// A glob pattern for entries to skip inside a folder, e.g. `*.tmp`, `node_modules`, `.DS_Store`.
public struct ExcludePattern: Hashable, Sendable, Codable, ExpressibleByStringLiteral {
    public var pattern: String

    public init(_ pattern: String) {
        self.pattern = pattern
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    public init(from decoder: any Decoder) throws {
        pattern = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(pattern)
    }

    /// Patterns suggested for new folder items.
    public static let suggestedDefaults: [ExcludePattern] = [".DS_Store", "*.tmp", "node_modules", "Caches"]
}
