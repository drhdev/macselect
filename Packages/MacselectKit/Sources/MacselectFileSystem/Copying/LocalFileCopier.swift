import Darwin
import Foundation
import MacselectModel
import MacselectPorts

/// Copies single files with `copyfile(3)`: content (as APFS clone where possible), permissions, dates,
/// extended attributes (including Finder tags) and ACLs. The SHA-256 is then streamed from the copy,
/// so it describes what really arrived at the destination.
///
/// Symbolic links are copied as links; their hash covers the link target path.
/// Partial copies are removed on failure and on cancellation.
public struct LocalFileCopier: FileCopying {
    /// Creates a copier. It holds no state.
    public init() {}

    // MARK: FileCopying

    public func copyFile(
        from source: URL,
        to destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws(MacselectError) -> CopyResult {
        if Task.isCancelled { throw .cancelled }
        let sourcePath = FileSystemFailure.path(of: source)
        let destinationPath = FileSystemFailure.path(of: destination)
        let kind = try Self.requireCopyableSource(at: sourcePath)
        try Self.createParent(of: destination)

        let reporter = CopyProgressReporter(progress: progress)
        do {
            try Self.runCopyfile(from: sourcePath, to: destinationPath, reporter: reporter)
            let result: CopyResult
            switch kind {
            case .symbolicLink:
                let target = try Self.linkTarget(at: sourcePath)
                result = CopyResult(bytes: Int64(target.count), sha256: StreamingHasher.hash(target))
            case .regularFile:
                // Clones report no progress during the copy, so progress continues while hashing.
                let hashed = try StreamingHasher.hash(path: destinationPath, bypassesCache: true) { bytes in
                    reporter.report(bytes)
                }
                result = CopyResult(bytes: hashed.bytes, sha256: hashed.sha256)
            }
            reporter.report(result.bytes)
            return result
        } catch {
            _ = unlink(destinationPath)
            throw error
        }
    }

    public func sha256(of url: URL) async throws(MacselectError) -> String {
        let path = FileSystemFailure.path(of: url)
        var status = stat()
        guard lstat(path, &status) == 0 else {
            throw FileSystemFailure.error(errno: errno, path: path, operation: .read)
        }
        if status.st_mode & S_IFMT == S_IFLNK { return StreamingHasher.hash(try Self.linkTarget(at: path)) }
        guard status.st_mode & S_IFMT == S_IFREG else { throw .readFailed(path: path, detail: "not a regular file") }
        return try StreamingHasher.hash(path: path).sha256
    }

    // MARK: Steps

    private enum SourceKind {
        case regularFile
        case symbolicLink
    }

    private static func requireCopyableSource(at path: String) throws(MacselectError) -> SourceKind {
        var status = stat()
        guard lstat(path, &status) == 0 else {
            throw FileSystemFailure.error(errno: errno, path: path, operation: .read)
        }
        switch status.st_mode & S_IFMT {
        case S_IFLNK:
            return .symbolicLink
        case S_IFREG:
            switch FileAccessProbe.probe(path: path) {
            case .readable: return .regularFile
            case .needsFullDiskAccess: throw .fullDiskAccessRequired(path: path)
            case .systemProtected: throw .systemProtected(path: path)
            case .noAccess, .needsRoot: throw .accessDenied(path: path)
            case nil: throw .sourceMissing(path: path)
            }
        default:
            throw .readFailed(path: path, detail: "not a regular file")
        }
    }

    private static func createParent(of destination: URL) throws(MacselectError) {
        let parent = destination.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        } catch {
            throw FileSystemFailure.error(error, path: FileSystemFailure.path(of: parent), operation: .write)
        }
    }

    private static func runCopyfile(from source: String, to destination: String, reporter: CopyProgressReporter)
        throws(MacselectError)
    {
        guard let state = copyfile_state_alloc() else {
            throw .writeFailed(path: destination, detail: "copyfile state unavailable")
        }
        defer { copyfile_state_free(state) }
        let context = Unmanaged.passUnretained(reporter).toOpaque()
        _ = copyfile_state_set(
            state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(copyCallback, to: UnsafeRawPointer.self))
        _ = copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), context)

        // `COPYFILE_CLONE` falls back to a real copy; it implies `COPYFILE_EXCL`, hence `COPYFILE_UNLINK`.
        let flags = copyfile_flags_t(COPYFILE_ALL | COPYFILE_CLONE | COPYFILE_UNLINK | COPYFILE_NOFOLLOW_SRC)
        let result = withExtendedLifetime(reporter) { copyfile(source, destination, state, flags) }
        if result == 0 { return }
        let code = errno
        if reporter.wasCancelled || Task.isCancelled { throw .cancelled }
        throw FileSystemFailure.error(errno: code, path: destination, operation: .write)
    }

    private static func linkTarget(at path: String) throws(MacselectError) -> Data {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX) + 1)
        let length = readlink(path, &buffer, buffer.count - 1)
        guard length >= 0 else { throw FileSystemFailure.error(errno: errno, path: path, operation: .read) }
        return Data(buffer[0..<length].map { UInt8(bitPattern: $0) })
    }
}

// MARK: - Progress callback

/// Receives `copyfile` callbacks; cancels the copy when the surrounding task is cancelled.
private let copyCallback: copyfile_callback_t = { what, stage, state, _, _, context in
    guard let context else { return COPYFILE_CONTINUE }
    let reporter = Unmanaged<CopyProgressReporter>.fromOpaque(context).takeUnretainedValue()
    if Task.isCancelled {
        reporter.markCancelled()
        return COPYFILE_QUIT
    }
    if what == COPYFILE_COPY_DATA, stage == COPYFILE_PROGRESS, let state {
        var copied: off_t = 0
        if copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied) == 0 {
            reporter.report(Int64(copied))
        }
    }
    return COPYFILE_CONTINUE
}

/// Forwards monotonically growing byte counts to the caller's progress closure.
///
/// Only used synchronously on the thread that runs one `copyFile` call, so it needs no locking.
private final class CopyProgressReporter {
    private let progress: @Sendable (Int64) -> Void
    private var lastReported: Int64 = -1
    private(set) var wasCancelled = false

    init(progress: @escaping @Sendable (Int64) -> Void) {
        self.progress = progress
    }

    func report(_ bytes: Int64) {
        guard bytes > lastReported else { return }
        lastReported = bytes
        progress(bytes)
    }

    func markCancelled() {
        wasCancelled = true
    }
}
