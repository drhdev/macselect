import Darwin
import Foundation
import MacselectModel
import MacselectPorts

/// Changes files in folders macselect owns (decision E8). Never used on source folders.
///
/// Writes are atomic: the data goes into a hidden temporary file next to the target, created with its final
/// permissions, and is then renamed into place.
public struct LocalFileWriter: FileWriting {
    static let ownerOnlyFileMode: mode_t = 0o600
    static let ownerOnlyDirectoryMode: mode_t = 0o700

    /// Creates a writer. It holds no state.
    public init() {}

    // MARK: Folders

    /// Creates the folder and its parents; an existing folder only gets its permissions adjusted.
    public func createDirectory(at url: URL, ownerOnly: Bool) async throws(MacselectError) {
        let path = FileSystemFailure.path(of: url)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw FileSystemFailure.error(error, path: path, operation: .write)
        }
        if ownerOnly, chmod(path, Self.ownerOnlyDirectoryMode) != 0 {
            throw FileSystemFailure.error(errno: errno, path: path, operation: .write)
        }
    }

    // MARK: Files

    /// Replaces the file atomically. Without `ownerOnly` the new file gets the default permissions.
    ///
    /// The data goes into a hidden temporary file in the target's own folder (`.<name>.<UUID>.tmp`), created
    /// exclusively with its final permissions, which `rename(2)` then moves over the target. The folder of the
    /// target is the only one touched: `itemReplacementDirectory` would create a root-owned, unreadable
    /// `.TemporaryItems` at the root of a mounted image, and `hdiutil create -srcfolder` then asks for
    /// administrator rights (decision E32). On any failure the temporary file is removed again.
    public func write(_ data: Data, to url: URL, ownerOnly: Bool) async throws(MacselectError) {
        let path = FileSystemFailure.path(of: url)
        let temporaryPath = FileSystemFailure.path(of: Self.temporarySibling(of: url))
        let mode = ownerOnly ? Self.ownerOnlyFileMode : 0o666
        try Self.writeNewFile(data, at: temporaryPath, mode: mode, reportedPath: path)
        if ownerOnly, chmod(temporaryPath, mode) != 0 {
            let code = errno
            unlink(temporaryPath)
            throw FileSystemFailure.error(errno: code, path: path, operation: .write)
        }
        if rename(temporaryPath, path) != 0 {
            let code = errno
            unlink(temporaryPath)
            throw FileSystemFailure.error(errno: code, path: path, operation: .write)
        }
    }

    /// Reads a whole file. Only for small files macselect owns (settings, collections, manifests).
    public func readData(at url: URL) async throws(MacselectError) -> Data {
        do {
            return try Data(contentsOf: url)
        } catch {
            // Like the in-memory fake: every failure, also a missing file, is `readFailed`.
            let detail = FileSystemFailure.posixCode(of: error).map(FileSystemFailure.describe)
            throw .readFailed(
                path: FileSystemFailure.path(of: url), detail: detail ?? (error as NSError).localizedDescription)
        }
    }

    /// Appends `line` and a line feed with a single `write(2)` in append mode; new files get `0600`.
    public func appendLine(_ line: Data, to url: URL) async throws(MacselectError) {
        let path = FileSystemFailure.path(of: url)
        let descriptor = open(path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, Self.ownerOnlyFileMode)
        guard descriptor >= 0 else { throw FileSystemFailure.error(errno: errno, path: path, operation: .write) }
        defer { close(descriptor) }
        var record = line
        record.append(0x0A)
        try Self.writeAll(record, to: descriptor, reportedPath: path)
    }

    /// Renames within a volume (replacing an existing file atomically) and moves across volumes.
    public func moveItem(from source: URL, to destination: URL) async throws(MacselectError) {
        let sourcePath = FileSystemFailure.path(of: source)
        let destinationPath = FileSystemFailure.path(of: destination)
        if rename(sourcePath, destinationPath) == 0 { return }
        let code = errno
        if code == ENOENT, access(sourcePath, F_OK) != 0 { throw .sourceMissing(path: sourcePath) }
        guard code == EXDEV else {
            throw FileSystemFailure.error(errno: code, path: destinationPath, operation: .write)
        }
        do {
            try FileManager.default.moveItem(at: source, to: destination)
        } catch {
            throw FileSystemFailure.error(error, path: destinationPath, operation: .write)
        }
    }

    /// Removes a file or a folder with its content. Missing items are fine.
    public func removeItem(at url: URL) async throws(MacselectError) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            if FileSystemFailure.posixCode(of: error) == ENOENT { return }
            if let cocoa = error as? CocoaError, cocoa.code == .fileNoSuchFile { return }
            throw FileSystemFailure.error(error, path: FileSystemFailure.path(of: url), operation: .write)
        }
    }

    // MARK: Extended attributes

    /// Sets an extended attribute on the item itself, not on a link target.
    public func setExtendedAttribute(_ name: String, value: Data, at url: URL) async throws(MacselectError) {
        let path = FileSystemFailure.path(of: url)
        let result = value.withUnsafeBytes { buffer in
            setxattr(path, name, buffer.baseAddress, buffer.count, 0, XATTR_NOFOLLOW)
        }
        if result != 0 {
            let code = errno
            throw code == ENOENT
                ? .sourceMissing(path: path) : FileSystemFailure.error(errno: code, path: path, operation: .write)
        }
    }

    /// Reads an extended attribute; `nil` when it is not set.
    public func extendedAttribute(_ name: String, at url: URL) async throws(MacselectError) -> Data? {
        let path = FileSystemFailure.path(of: url)
        while true {
            let size = getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW)
            if size < 0 { return try Self.missingAttribute(errno: errno, path: path) }
            var data = Data(count: size)
            let read = data.withUnsafeMutableBytes { buffer in
                getxattr(path, name, buffer.baseAddress, size, 0, XATTR_NOFOLLOW)
            }
            if read < 0 {
                let code = errno
                // The attribute grew between both calls; ask again for the new size.
                if code == ERANGE { continue }
                return try Self.missingAttribute(errno: code, path: path)
            }
            return data.prefix(read)
        }
    }

    // MARK: Helpers

    /// Longest part of the target's name kept in the temporary name, so it stays below `NAME_MAX`.
    static let maximumNameStemLength = 64

    /// A hidden, unique file next to `url`: `.<name>.<UUID>.tmp`.
    static func temporarySibling(of url: URL) -> URL {
        let stem = String(String.UnicodeScalarView(url.lastPathComponent.unicodeScalars.prefix(maximumNameStemLength)))
        return url.deletingLastPathComponent().appending(path: ".\(stem).\(UUID().uuidString).tmp")
    }

    private static func missingAttribute(errno code: Int32, path: String) throws(MacselectError) -> Data? {
        if code == ENOATTR { return nil }
        throw FileSystemFailure.error(errno: code, path: path, operation: .read)
    }

    /// Creates `path` exclusively and writes `data`; a file it created is removed again when writing fails.
    private static func writeNewFile(_ data: Data, at path: String, mode: mode_t, reportedPath: String)
        throws(MacselectError)
    {
        let descriptor = open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, mode)
        guard descriptor >= 0 else {
            throw FileSystemFailure.error(errno: errno, path: reportedPath, operation: .write)
        }
        do throws(MacselectError) {
            try writeAll(data, to: descriptor, reportedPath: reportedPath)
            if fsync(descriptor) != 0 {
                throw FileSystemFailure.error(errno: errno, path: reportedPath, operation: .write)
            }
        } catch {
            close(descriptor)
            unlink(path)
            throw error
        }
        close(descriptor)
    }

    private static func writeAll(_ data: Data, to descriptor: Int32, reportedPath: String) throws(MacselectError) {
        let failure: Int32? = data.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let written = Darwin.write(descriptor, buffer.baseAddress?.advanced(by: offset), buffer.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    return errno
                }
                offset += written
            }
            return nil
        }
        if let failure { throw FileSystemFailure.error(errno: failure, path: reportedPath, operation: .write) }
    }
}
