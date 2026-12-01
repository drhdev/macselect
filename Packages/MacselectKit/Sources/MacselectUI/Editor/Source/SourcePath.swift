import Foundation
import MacselectModel

/// Path helpers for the source browser. All comparisons use plain paths without a trailing slash,
/// because `URL` equality distinguishes `/a/b` from `/a/b/`.
nonisolated enum SourcePath {
    /// The standardized path of `url` without a trailing slash; `/` for the root.
    static func key(_ url: URL) -> String {
        normalize(url.path(percentEncoded: false))
    }

    /// Standardizes a path string and removes a trailing slash.
    static func normalize(_ path: String) -> String {
        let standardized = (path as NSString).standardizingPath
        if standardized.isEmpty { return "/" }
        if standardized.count > 1 && standardized.hasSuffix("/") { return String(standardized.dropLast()) }
        return standardized
    }

    /// A folder URL in canonical form, so equal folders compare equal.
    static func folder(_ url: URL) -> URL {
        URL(filePath: key(url), directoryHint: .isDirectory)
    }

    /// A folder URL for a path string.
    static func folder(path: String) -> URL {
        URL(filePath: normalize(path), directoryHint: .isDirectory)
    }

    /// The enclosing folder, or `nil` for the root.
    static func parent(of url: URL) -> URL? {
        let path = key(url)
        guard path != "/" else { return nil }
        return folder(path: (path as NSString).deletingLastPathComponent)
    }

    /// Every folder from the root down to `url`, including `url` itself.
    static func components(of url: URL) -> [URL] {
        var result: [URL] = []
        var current: URL? = folder(url)
        while let folder = current {
            result.append(folder)
            current = parent(of: folder)
        }
        return result.reversed()
    }

    /// Paths of all ancestors of `path`, nearest first, ending with `/`.
    static func ancestorKeys(of path: String) -> [String] {
        var result: [String] = []
        var current = normalize(path)
        while current != "/" {
            current = (current as NSString).deletingLastPathComponent
            if current.isEmpty { current = "/" }
            result.append(current)
        }
        return result
    }

    /// The path for display, with the home folder abbreviated as `~`.
    static func display(_ url: URL, home: URL) -> String {
        HomeDirectoryPath.abbreviate(key(url), home: key(home))
    }

    /// Short name of a folder for tabs and the path bar.
    static func name(of url: URL, home: URL) -> String {
        let path = key(url)
        if path == key(home) { return "~" }
        if path == "/" { return "/" }
        return (path as NSString).lastPathComponent
    }
}
