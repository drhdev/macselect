import Foundation
import MacselectModel

/// Where a restored file goes. Existing files are never overwritten: the copy gets " (restored)" or
/// " (restored 2)", … before the extension.
enum RestoreTarget {
    /// The original location of an entry on this Mac.
    static func originalURL(of entry: ManifestEntry, home: URL) -> URL {
        URL(filePath: HomeDirectoryPath.expand(entry.originalPath, home: home.path(percentEncoded: false)))
    }

    /// The location inside a folder the user chose.
    static func url(of entry: ManifestEntry, in folder: URL) -> URL {
        folder.appending(path: (entry.targetPath as NSString).lastPathComponent)
    }

    /// A free variant of `url`.
    /// - Parameters:
    ///   - url: the preferred location.
    ///   - maximumAttempts: how many numbered variants are tried.
    ///   - exists: checks whether something is already at a location.
    /// - Returns: `url` itself when free, otherwise the first free variant; `nil` when all are taken.
    static func freeURL(
        for url: URL, maximumAttempts: Int = 100, exists: (URL) async -> Bool
    ) async -> URL? {
        if await !exists(url) { return url }
        let folder = url.deletingLastPathComponent()
        let fileExtension = url.pathExtension
        let baseName = url.deletingPathExtension().lastPathComponent
        for attempt in 1...maximumAttempts {
            let suffix = attempt == 1 ? "restored" : "restored \(attempt)"
            var name = "\(baseName) (\(suffix))"
            if !fileExtension.isEmpty { name += ".\(fileExtension)" }
            let candidate = folder.appending(path: name)
            if await !exists(candidate) { return candidate }
        }
        return nil
    }
}
