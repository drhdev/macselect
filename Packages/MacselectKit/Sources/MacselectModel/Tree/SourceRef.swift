import Foundation

/// Points to a file or folder on this Mac. The path is stored with `~` for the home directory
/// so exported collections survive a move to another Mac or user (concept §7.4).
public struct SourceRef: Hashable, Sendable, Codable {
    /// Path, possibly starting with `~`.
    public var path: String
    /// Bookmark data to find a moved item again. Only set for fixed items, never for rules.
    public var bookmark: Data?

    public init(path: String, bookmark: Data? = nil) {
        self.path = path
        self.bookmark = bookmark
    }

    /// Creates a reference from an absolute URL, abbreviating the home directory.
    public init(url: URL, home: URL, bookmark: Data? = nil) {
        self.init(
            path: HomeDirectoryPath.abbreviate(url.path(percentEncoded: false), home: home.path(percentEncoded: false)),
            bookmark: bookmark)
    }

    /// The absolute file URL for the given home directory.
    public func resolvedURL(home: URL) -> URL {
        URL(filePath: HomeDirectoryPath.expand(path, home: home.path(percentEncoded: false)))
    }

    /// The last path component, used as default display name.
    public var displayName: String {
        (path as NSString).lastPathComponent
    }

    // MARK: Codable

    // Concept §8 uses "path" for items and "folder" for rules; both decode, "path" is written.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        if let path: String = try container.decodeIfPresent("path") {
            self.path = path
        } else {
            self.path = try container.decode("folder")
        }
        bookmark = try container.decodeIfPresent("bookmark")
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        try container.encode(path, for: "path")
        try container.encodeIfPresent(bookmark, for: "bookmark")
    }
}
