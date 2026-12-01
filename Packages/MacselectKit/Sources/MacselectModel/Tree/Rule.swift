/// A dynamic entry: a folder plus conditions, evaluated anew on every run (concept §4.3).
public struct Rule: Hashable, Sendable, Codable {
    /// How `patterns` are interpreted.
    public enum PatternSyntax: String, Hashable, Sendable, Codable {
        case glob
        case regex
    }

    /// Which matching files are selected.
    public enum Selection: Hashable, Sendable, Codable {
        case newest(Int)
        case all
        case modifiedWithin(days: Int)

        public init(from decoder: any Decoder) throws {
            if let single = try? decoder.singleValueContainer(), let value = try? single.decode(String.self) {
                guard value == "all" else {
                    throw DecodingError.dataCorruptedError(in: single, debugDescription: "Unknown selection \(value)")
                }
                self = .all
                return
            }
            let container = try decoder.container(keyedBy: AnyCodingKey.self)
            if let count: Int = try container.decodeIfPresent("newest") {
                self = .newest(count)
            } else {
                self = .modifiedWithin(days: try container.decode("modifiedWithinDays"))
            }
        }

        public func encode(to encoder: any Encoder) throws {
            switch self {
            case .all:
                var container = encoder.singleValueContainer()
                try container.encode("all")
            case .newest(let count):
                var container = encoder.container(keyedBy: AnyCodingKey.self)
                try container.encode(count, for: "newest")
            case .modifiedWithin(let days):
                var container = encoder.container(keyedBy: AnyCodingKey.self)
                try container.encode(days, for: "modifiedWithinDays")
            }
        }
    }

    /// Date used for sorting and for `newest`/`modifiedWithin`.
    public enum SortKey: String, Hashable, Sendable, Codable {
        case modificationDate
        case creationDate
    }

    public var source: SourceRef
    public var patterns: [String]
    public var syntax: PatternSyntax
    public var selection: Selection
    public var sortKey: SortKey
    public var recursive: Bool
    /// Freshness warning threshold: warn when the newest match is older than this.
    public var maxAgeDays: Int?
    public var exclude: [ExcludePattern]

    public init(
        source: SourceRef,
        patterns: [String],
        syntax: PatternSyntax = .glob,
        selection: Selection = .all,
        sortKey: SortKey = .modificationDate,
        recursive: Bool = false,
        maxAgeDays: Int? = nil,
        exclude: [ExcludePattern] = []
    ) {
        self.source = source
        self.patterns = patterns
        self.syntax = syntax
        self.selection = selection
        self.sortKey = sortKey
        self.recursive = recursive
        self.maxAgeDays = maxAgeDays
        self.exclude = exclude
    }

    // MARK: Codable

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        source = try container.decode("source")
        patterns = try container.decode("patterns")
        syntax = try container.decodeIfPresent("syntax") ?? .glob
        selection = try container.decodeIfPresent("select") ?? .all
        sortKey = try container.decodeIfPresent("sortBy") ?? .modificationDate
        recursive = try container.decodeIfPresent("recursive") ?? false
        maxAgeDays = try container.decodeIfPresent("maxAgeDays")
        exclude = try container.decodeIfPresent("exclude") ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(source, for: "source")
        try container.encode(patterns, for: "patterns")
        try container.encode(syntax, for: "syntax")
        try container.encode(selection, for: "select")
        try container.encode(sortKey, for: "sortBy")
        try container.encode(recursive, for: "recursive")
        try container.encodeIfPresent(maxAgeDays, for: "maxAgeDays")
        if !exclude.isEmpty { try container.encode(exclude, for: "exclude") }
    }
}
