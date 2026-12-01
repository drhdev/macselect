import Darwin
import Foundation
import MacselectModel
import MacselectPorts
import Synchronization

/// Reads the local file system with prefetched resource keys (CLAUDE.md 3a).
///
/// Only the visible folder is listed; whole trees are walked with one `FileManager` enumerator.
/// Items that cannot be read are classified with a read-only probe (`FileAccessProbe`).
public struct LocalFileSystemReader: FileSystemReading {
    /// The resource keys every listing prefetches, and nothing more.
    static let resourceKeys: [URLResourceKey] = [
        .nameKey, .isDirectoryKey, .isPackageKey, .isHiddenKey, .isSymbolicLinkKey, .fileSizeKey,
        .creationDateKey, .contentModificationDateKey, .isReadableKey,
    ]
    private static let resourceKeySet = Set(resourceKeys)

    /// Creates a reader. It holds no state.
    public init() {}

    // MARK: FileSystemReading

    /// Metadata of one item; the access state comes from a real read probe.
    public func item(at url: URL) async throws(MacselectError) -> FileItem {
        let path = FileSystemFailure.path(of: url)
        guard let access = FileAccessProbe.probe(path: path) else { throw .sourceMissing(path: path) }
        var freshURL = url
        freshURL.removeAllCachedResourceValues()
        do {
            let values = try freshURL.resourceValues(forKeys: Self.resourceKeySet)
            return Self.makeItem(url: url, values: values, access: access)
        } catch {
            throw FileSystemFailure.error(error, path: path, operation: .read)
        }
    }

    /// Direct children sorted like the Finder. Child folders are probed, so folders protected by
    /// privacy settings show up as `needsFullDiskAccess` before the user opens them.
    public func contentsOfDirectory(at url: URL, includeHidden: Bool) async throws(MacselectError) -> [FileItem] {
        try Self.listDirectory(at: url, includeHidden: includeHidden)
    }

    /// Everything below `url` in path order, including hidden items. Excluded names are skipped
    /// together with their content. Folders that cannot be opened are returned with their access state.
    public func subtree(at url: URL, excluding patterns: [ExcludePattern]) async throws(MacselectError)
        -> [FileItem]
    {
        try Self.walk(url, excluding: patterns)
    }

    /// Whether anything exists at `url`; a dangling symbolic link counts as existing.
    public func itemExists(at url: URL) async -> Bool {
        var status = stat()
        return lstat(FileSystemFailure.path(of: url), &status) == 0
    }

    // MARK: Enumeration

    /// Synchronous, because `NSEnumerator` iteration is unavailable in asynchronous contexts.
    private static func listDirectory(at url: URL, includeHidden: Bool) throws(MacselectError) -> [FileItem] {
        try Self.requireReadableDirectory(url)
        var options: FileManager.DirectoryEnumerationOptions = [.skipsSubdirectoryDescendants]
        if !includeHidden { options.insert(.skipsHiddenFiles) }
        let collector = FailureCollector()
        guard
            let enumerator = FileManager.default.enumerator(
                at: url.resolvingSymlinksInPath(), includingPropertiesForKeys: Self.resourceKeys, options: options,
                errorHandler: collector.record)
        else { throw .readFailed(path: FileSystemFailure.path(of: url), detail: "enumerator unavailable") }

        var items: [FileItem] = []
        for case let child as URL in enumerator {
            guard let values = try? child.resourceValues(forKeys: Self.resourceKeySet) else { continue }
            let childURL = url.appending(
                path: values.name ?? child.lastPathComponent,
                directoryHint: values.isDirectory == true ? .isDirectory : .notDirectory)
            let needsProbe = values.isDirectory == true || values.isReadable == false
            let access = needsProbe ? FileAccessProbe.probe(path: FileSystemFailure.path(of: child)) : .readable
            items.append(Self.makeItem(url: childURL, values: values, access: access ?? .noAccess))
        }
        try Self.checkCancellation()
        return items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func walk(_ url: URL, excluding patterns: [ExcludePattern]) throws(MacselectError) -> [FileItem] {
        let path = FileSystemFailure.path(of: url)
        guard FileAccessProbe.probe(path: path, followsLinks: true) != nil else { throw .sourceMissing(path: path) }
        guard Self.isDirectory(path: path) else { return [] }
        try Self.requireReadableDirectory(url)

        // Enumerate the real folder when `url` is a link to it, and report the children below `url`.
        let base = url.resolvingSymlinksInPath()
        let collector = FailureCollector()
        guard
            let enumerator = FileManager.default.enumerator(
                at: base, includingPropertiesForKeys: Self.resourceKeys, options: [], errorHandler: collector.record)
        else { throw .readFailed(path: path, detail: "enumerator unavailable") }

        var collected: [(url: URL, resolvedPath: String, values: URLResourceValues)] = []
        for case let child as URL in enumerator {
            if collected.count % 1_000 == 0 { try Self.checkCancellation() }
            guard let values = try? child.resourceValues(forKeys: Self.resourceKeySet) else { continue }
            let name = values.name ?? child.lastPathComponent
            if ExcludeMatcher.matchesAny(name, patterns: patterns) {
                if values.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            let reportedURL = url.appending(
                path: child.pathComponents.suffix(enumerator.level).joined(separator: "/"),
                directoryHint: values.isDirectory == true ? .isDirectory : .notDirectory)
            collected.append((reportedURL, Self.normalized(FileSystemFailure.path(of: child)), values))
        }
        try Self.checkCancellation()

        let failedPaths = collector.paths
        let items = collected.map { entry in
            let unreadable = entry.values.isReadable == false || failedPaths.contains(entry.resolvedPath)
            let access = unreadable ? (FileAccessProbe.probe(path: entry.resolvedPath) ?? .noAccess) : .readable
            return Self.makeItem(url: entry.url, values: entry.values, access: access)
        }
        return items.sorted { FileSystemFailure.path(of: $0.url) < FileSystemFailure.path(of: $1.url) }
    }

    // MARK: Helpers

    static func makeItem(url: URL, values: URLResourceValues, access: FileAccess) -> FileItem {
        FileItem(
            url: url,
            name: values.name ?? url.lastPathComponent,
            isDirectory: values.isDirectory ?? false,
            isPackage: values.isPackage ?? false,
            isHidden: values.isHidden ?? false,
            isSymbolicLink: values.isSymbolicLink ?? false,
            size: Int64(values.fileSize ?? 0),
            creationDate: values.creationDate,
            modificationDate: values.contentModificationDate,
            access: access)
    }

    /// Throws the matching error unless `url` is a folder the user can open.
    private static func requireReadableDirectory(_ url: URL) throws(MacselectError) {
        let path = FileSystemFailure.path(of: url)
        guard let access = FileAccessProbe.probe(path: path, followsLinks: true) else {
            throw .sourceMissing(path: path)
        }
        guard isDirectory(path: path) else { throw .readFailed(path: path, detail: "not a directory") }
        switch access {
        case .readable: return
        case .needsFullDiskAccess: throw .fullDiskAccessRequired(path: path)
        case .systemProtected: throw .systemProtected(path: path)
        case .noAccess, .needsRoot: throw .accessDenied(path: path)
        }
    }

    private static func isDirectory(path: String) -> Bool {
        var status = stat()
        return stat(path, &status) == 0 && status.st_mode & S_IFMT == S_IFDIR
    }

    /// A path without a trailing slash, so folder URLs and file URLs compare equal.
    static func normalized(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    private static func checkCancellation() throws(MacselectError) {
        if Task.isCancelled { throw .cancelled }
    }
}

/// Collects the folders an enumerator could not open; the enumerator keeps going.
private final class FailureCollector: Sendable {
    private let failed = Mutex<Set<String>>([])

    var paths: Set<String> { failed.withLock { $0 } }

    @Sendable func record(_ url: URL, _ error: any Error) -> Bool {
        let path = FileSystemFailure.path(of: url)
        failed.withLock { _ = $0.insert(LocalFileSystemReader.normalized(path)) }
        fileSystemLogger.debug(
            "Skipped unreadable folder \(path, privacy: .private): \(error.localizedDescription, privacy: .public)")
        return true
    }
}
