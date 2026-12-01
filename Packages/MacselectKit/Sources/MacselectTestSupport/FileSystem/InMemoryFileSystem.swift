import CryptoKit
import Foundation
import MacselectModel
import MacselectPorts

/// A complete file system in memory with timestamps, access states and extended attributes.
/// Implements reading, writing and copying, so engine code can be tested without touching the disk.
public actor InMemoryFileSystem: FileSystemReading, FileWriting, FileCopying {
    struct Node {
        var isDirectory: Bool
        var contents: Data
        var creationDate: Date
        var modificationDate: Date
        var access: FileAccess
        var attributes: [String: Data]
    }

    private var nodes: [String: Node] = [:]
    private var now: Date
    /// Paths whose next write or copy fails, to test cleanup paths.
    private var failingPaths: Set<String> = []

    public init(now: Date = Date(timeIntervalSince1970: 1_796_000_000)) {
        self.now = now
        nodes["/"] = Node(
            isDirectory: true, contents: Data(), creationDate: now, modificationDate: now, access: .readable,
            attributes: [:])
    }

    // MARK: Setup

    /// Adds a file and all missing parent folders.
    public func addFile(
        _ path: String, contents: Data = Data(), modified: Date? = nil, created: Date? = nil,
        access: FileAccess = .readable
    ) {
        addParents(of: path)
        nodes[normalize(path)] = Node(
            isDirectory: false, contents: contents, creationDate: created ?? modified ?? now,
            modificationDate: modified ?? now, access: access, attributes: [:])
    }

    /// Adds a file of `size` bytes without keeping real content beyond the size.
    public func addFile(_ path: String, size: Int, modified: Date? = nil, access: FileAccess = .readable) {
        addFile(path, contents: Data(count: size), modified: modified, access: access)
    }

    public func addDirectory(_ path: String, access: FileAccess = .readable) {
        addParents(of: path)
        nodes[normalize(path)] = Node(
            isDirectory: true, contents: Data(), creationDate: now, modificationDate: now, access: access,
            attributes: [:])
    }

    public func failOperations(at path: String) {
        failingPaths.insert(normalize(path))
    }

    /// All paths below `prefix`, sorted; for assertions such as "nothing left behind".
    public func allPaths(below prefix: String = "/") -> [String] {
        let base = normalize(prefix)
        return nodes.keys.filter { $0 != base && isBelow($0, base) }.sorted()
    }

    public func contents(of path: String) -> Data? {
        nodes[normalize(path)]?.contents
    }

    // MARK: FileSystemReading

    public func item(at url: URL) throws(MacselectError) -> FileItem {
        let path = normalize(url.path(percentEncoded: false))
        guard let node = nodes[path] else { throw .sourceMissing(path: path) }
        return makeItem(path: path, node: node)
    }

    public func contentsOfDirectory(at url: URL, includeHidden: Bool) throws(MacselectError) -> [FileItem] {
        let path = normalize(url.path(percentEncoded: false))
        guard let node = nodes[path] else { throw .sourceMissing(path: path) }
        guard node.isDirectory else { throw .readFailed(path: path, detail: "not a directory") }
        guard node.access == .readable else { throw .accessDenied(path: path) }
        return children(of: path)
            .map { makeItem(path: $0, node: nodes[$0] ?? node) }
            .filter { includeHidden || !$0.isHidden }
    }

    public func subtree(at url: URL, excluding patterns: [ExcludePattern]) throws(MacselectError) -> [FileItem] {
        let path = normalize(url.path(percentEncoded: false))
        guard nodes[path] != nil else { throw .sourceMissing(path: path) }
        var result: [FileItem] = []
        var queue = children(of: path)
        while !queue.isEmpty {
            let child = queue.removeFirst()
            let name = (child as NSString).lastPathComponent
            guard !GlobMatcher.matchesAny(name, patterns: patterns.map(\.pattern)), let node = nodes[child] else {
                continue
            }
            result.append(makeItem(path: child, node: node))
            if node.isDirectory { queue.append(contentsOf: children(of: child)) }
        }
        return result.sorted { $0.url.path() < $1.url.path() }
    }

    public func itemExists(at url: URL) -> Bool {
        nodes[normalize(url.path(percentEncoded: false))] != nil
    }

    // MARK: FileWriting

    public func createDirectory(at url: URL, ownerOnly: Bool) throws(MacselectError) {
        let path = try checkWritable(url)
        if nodes[path]?.isDirectory == true { return }
        addDirectory(path)
    }

    public func write(_ data: Data, to url: URL, ownerOnly: Bool) throws(MacselectError) {
        let path = try checkWritable(url)
        addFile(path, contents: data)
    }

    public func readData(at url: URL) throws(MacselectError) -> Data {
        let path = normalize(url.path(percentEncoded: false))
        guard let node = nodes[path], !node.isDirectory else { throw .readFailed(path: path, detail: "missing") }
        return node.contents
    }

    public func appendLine(_ line: Data, to url: URL) throws(MacselectError) {
        let path = try checkWritable(url)
        var data = nodes[path]?.contents ?? Data()
        data.append(line)
        data.append(0x0A)
        addFile(path, contents: data)
    }

    public func moveItem(from source: URL, to destination: URL) throws(MacselectError) {
        let from = normalize(source.path(percentEncoded: false))
        let to = try checkWritable(destination)
        guard nodes[from] != nil else { throw .sourceMissing(path: from) }
        let moved = nodes.filter { $0.key == from || isBelow($0.key, from) }
        for (path, node) in moved {
            nodes.removeValue(forKey: path)
            nodes[to + path.dropFirst(from.count)] = node
        }
    }

    public func removeItem(at url: URL) throws(MacselectError) {
        let path = try checkWritable(url)
        for key in nodes.keys where key == path || isBelow(key, path) {
            nodes.removeValue(forKey: key)
        }
    }

    public func setExtendedAttribute(_ name: String, value: Data, at url: URL) throws(MacselectError) {
        let path = try checkWritable(url)
        guard nodes[path] != nil else { throw .sourceMissing(path: path) }
        nodes[path]?.attributes[name] = value
    }

    public func extendedAttribute(_ name: String, at url: URL) throws(MacselectError) -> Data? {
        let path = normalize(url.path(percentEncoded: false))
        guard let node = nodes[path] else { throw .sourceMissing(path: path) }
        return node.attributes[name]
    }

    // MARK: FileCopying

    public func copyFile(
        from source: URL, to destination: URL, progress: @escaping @Sendable (Int64) -> Void
    ) throws(MacselectError) -> CopyResult {
        let from = normalize(source.path(percentEncoded: false))
        guard let node = nodes[from] else { throw .sourceMissing(path: from) }
        guard node.access == .readable else { throw .accessDenied(path: from) }
        let to = try checkWritable(destination)
        if Task.isCancelled { throw .cancelled }
        addParents(of: to)
        nodes[to] = node
        progress(Int64(node.contents.count))
        return CopyResult(bytes: Int64(node.contents.count), sha256: Self.hash(node.contents))
    }

    public func sha256(of url: URL) throws(MacselectError) -> String {
        Self.hash(try readData(at: url))
    }

    // MARK: Helpers

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func checkWritable(_ url: URL) throws(MacselectError) -> String {
        let path = normalize(url.path(percentEncoded: false))
        if failingPaths.contains(path) { throw .writeFailed(path: path, detail: "injected failure") }
        return path
    }

    private func makeItem(path: String, node: Node) -> FileItem {
        let name = (path as NSString).lastPathComponent
        return FileItem(
            url: URL(filePath: path, directoryHint: node.isDirectory ? .isDirectory : .notDirectory),
            name: name,
            isDirectory: node.isDirectory,
            isPackage: node.isDirectory && !name.hasPrefix(".") && name.contains("."),
            isHidden: name.hasPrefix("."),
            size: Int64(node.contents.count),
            creationDate: node.creationDate,
            modificationDate: node.modificationDate,
            access: node.access)
    }

    private func children(of path: String) -> [String] {
        nodes.keys.filter { $0 != path && (($0 as NSString).deletingLastPathComponent == path) }.sorted()
    }

    private func addParents(of path: String) {
        var parent = (normalize(path) as NSString).deletingLastPathComponent
        while parent != "/" && nodes[parent] == nil {
            nodes[parent] = Node(
                isDirectory: true, contents: Data(), creationDate: now, modificationDate: now, access: .readable,
                attributes: [:])
            parent = (parent as NSString).deletingLastPathComponent
        }
    }

    private func normalize(_ path: String) -> String {
        let standardized = (path as NSString).standardizingPath
        return standardized.isEmpty ? "/" : standardized
    }

    private func isBelow(_ path: String, _ base: String) -> Bool {
        base == "/" ? path.hasPrefix("/") : path.hasPrefix(base + "/")
    }
}
