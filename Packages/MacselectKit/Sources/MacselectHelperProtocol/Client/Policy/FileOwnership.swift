import Darwin

/// Owner, permission bits and kind of one file system entry, as `lstat`/`fstat` report it.
public struct FileOwnership: Hashable, Sendable {
    /// Kind of the entry. Symbolic links are never followed by the helper's checks.
    public enum Kind: Hashable, Sendable {
        case regularFile
        case directory
        case symbolicLink
        case other
    }

    public var ownerUID: uid_t
    /// Permission bits (`st_mode & 0o7777`).
    public var permissions: mode_t
    public var kind: Kind
    /// Number of hard links (`st_nlink`).
    public var linkCount: Int

    /// Creates the facts from explicit values.
    public init(ownerUID: uid_t, permissions: mode_t, kind: Kind, linkCount: Int = 1) {
        self.ownerUID = ownerUID
        self.permissions = permissions
        self.kind = kind
        self.linkCount = linkCount
    }

    /// Reads the facts from a `stat` structure.
    public init(_ status: stat) {
        let kind: Kind =
            switch status.st_mode & S_IFMT {
            case S_IFREG: .regularFile
            case S_IFDIR: .directory
            case S_IFLNK: .symbolicLink
            default: .other
            }
        self.init(
            ownerUID: status.st_uid, permissions: status.st_mode & 0o7777, kind: kind,
            linkCount: Int(status.st_nlink))
    }

    /// Whether group or others may write.
    public var isWritableByOthers: Bool { permissions & 0o022 != 0 }

    /// `lstat` of a path.
    /// - Parameter path: the path, the last component is not followed.
    /// - Returns: the facts; `nil` if it does not exist or cannot be read.
    public static func of(path: String) -> FileOwnership? {
        var status = stat()
        guard lstat(path, &status) == 0 else { return nil }
        return FileOwnership(status)
    }

    /// `fstat` of an open descriptor.
    /// - Parameter descriptor: an open file descriptor.
    /// - Returns: the facts; `nil` if `fstat` fails.
    public static func of(descriptor: Int32) -> FileOwnership? {
        var status = stat()
        guard fstat(descriptor, &status) == 0 else { return nil }
        return FileOwnership(status)
    }
}
