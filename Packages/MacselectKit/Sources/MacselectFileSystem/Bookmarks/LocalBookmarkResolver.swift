import Foundation
import MacselectModel
import MacselectPorts

/// Creates and resolves bookmarks for fixed entries and destinations (concept §7.4).
///
/// Resolution never shows UI and never mounts volumes; a bookmark to an unmounted drive or share
/// fails with `sourceMissing` instead. A resolution counts as stale when the system says so or the item
/// now lives at a different path, so the UI can offer “moved to … – accept?”.
public struct LocalBookmarkResolver: BookmarkResolving {
    /// Creates a resolver. It holds no state.
    public init() {}

    /// Bookmark data for an existing item.
    public func makeBookmark(for url: URL) async throws(MacselectError) -> Data {
        do {
            return try url.bookmarkData(options: [], includingResourceValuesForKeys: [.pathKey], relativeTo: nil)
        } catch {
            throw FileSystemFailure.error(error, path: FileSystemFailure.path(of: url), operation: .read)
        }
    }

    /// Finds the item again, also after it was renamed or moved on the same volume.
    public func resolveBookmark(_ data: Data) async throws(MacselectError) -> BookmarkResolution {
        let recordedPath = Self.recordedPath(in: data)
        var systemSaysStale = false
        let url: URL
        do {
            url = try URL(
                resolvingBookmarkData: data, options: [.withoutUI, .withoutMounting], relativeTo: nil,
                bookmarkDataIsStale: &systemSaysStale)
        } catch {
            fileSystemLogger.info("Bookmark could not be resolved: \(error.localizedDescription, privacy: .public)")
            throw .sourceMissing(path: recordedPath ?? "")
        }
        let moved = recordedPath.map { Self.standardized($0) != Self.standardized(url.path(percentEncoded: false)) }
        return BookmarkResolution(url: url, isStale: systemSaysStale || moved == true)
    }

    // MARK: Helpers

    /// The path stored in the bookmark when it was created, read without resolving it.
    static func recordedPath(in data: Data) -> String? {
        let values = URL.resourceValues(forKeys: [.pathKey], fromBookmarkData: data)
        return values?.path
    }

    /// Removes `/private` differences such as `/var` versus `/private/var` and trailing slashes.
    private static func standardized(_ path: String) -> String {
        let resolved = URL(filePath: path).resolvingSymlinksInPath().path(percentEncoded: false)
        return resolved.count > 1 && resolved.hasSuffix("/") ? String(resolved.dropLast()) : resolved
    }
}
