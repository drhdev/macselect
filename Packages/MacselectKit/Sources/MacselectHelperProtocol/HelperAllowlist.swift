/// Format of `allowlist.json`: which root paths the helper may read.
public struct HelperAllowlist: Hashable, Sendable, Codable {
    public static let currentVersion = 1

    public var version: Int
    /// Absolute paths. A folder allows everything below it.
    public var paths: [String]

    public init(paths: [String]) {
        self.version = Self.currentVersion
        self.paths = paths
    }

    /// Whether `path` is the same as or below an allowlisted path. Rejects `..` components.
    public func allows(_ path: String) -> Bool {
        guard path.hasPrefix("/"), !path.split(separator: "/").contains("..") else { return false }
        return paths.contains { allowed in
            path == allowed || path.hasPrefix(allowed.hasSuffix("/") ? allowed : allowed + "/")
        }
    }
}

/// Result per copied file, JSON-encoded in the XPC reply.
public struct HelperCopyResult: Hashable, Sendable, Codable {
    public var targetPath: String
    public var bytes: Int64
    public var sha256: String

    public init(targetPath: String, bytes: Int64, sha256: String) {
        self.targetPath = targetPath
        self.bytes = bytes
        self.sha256 = sha256
    }
}
