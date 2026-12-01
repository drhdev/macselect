import Foundation

/// Path helpers for source URLs and target paths inside the image (`/`-separated, no leading slash).
enum ResolverPath {
    /// The file system path of `url` without a trailing slash (except for `/`).
    static func normalized(_ url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        guard path.count > 1, path.hasSuffix("/") else { return path }
        return String(path.dropLast())
    }

    /// Path of `child` relative to `root`, or `nil` when it does not lie below `root`.
    static func relative(_ child: URL, to root: URL) -> String? {
        let base = normalized(root)
        let path = normalized(child)
        let prefix = base == "/" ? "/" : base + "/"
        guard path.hasPrefix(prefix), path.count > prefix.count else { return nil }
        return String(path.dropFirst(prefix.count))
    }

    /// Joins target path components, skipping empty ones.
    static func join(_ components: String...) -> String {
        components.filter { !$0.isEmpty }.joined(separator: "/")
    }

    /// The target path that recreates the original location below the image root, e.g. `Users/enrico/.ssh`.
    static func originalPath(of url: URL) -> String {
        let path = normalized(url)
        return path.hasPrefix("/") ? String(path.dropFirst()) : path
    }

    /// The parent part of an original-path target, e.g. `Users/enrico` for `/Users/enrico/.ssh`.
    static func originalParent(of url: URL) -> String {
        originalPath(of: url.deletingLastPathComponent())
    }

    /// Last component of a target path.
    static func lastComponent(of targetPath: String) -> String {
        targetPath.split(separator: "/").last.map(String.init) ?? targetPath
    }
}
