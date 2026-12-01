import Foundation
import MacselectModel

/// Result of resolving bookmark data.
public struct BookmarkResolution: Hashable, Sendable {
    public var url: URL
    /// The bookmark should be recreated.
    public var isStale: Bool

    public init(url: URL, isStale: Bool) {
        self.url = url
        self.isStale = isStale
    }
}

/// Bookmarks find moved items again (concept §7.4). Implemented by A5.
public protocol BookmarkResolving: Sendable {
    func makeBookmark(for url: URL) async throws(MacselectError) -> Data
    func resolveBookmark(_ data: Data) async throws(MacselectError) -> BookmarkResolution
}
