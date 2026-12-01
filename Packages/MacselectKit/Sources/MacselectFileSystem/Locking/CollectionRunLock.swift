import Darwin
import Foundation
import MacselectModel
import os

/// An advisory lock per collection that the app and the command-line tool share, so a collection is never
/// backed up by two processes at once (concept §7.2). Based on `flock(2)` on a file in
/// `AppPaths.temporaryRoot/Locks`: the kernel releases it when the process ends, so a crash leaves no
/// stale lock behind.
public struct CollectionRunLock: Sendable {
    private static let logger = Logger(subsystem: "local.macselect", category: "FileSystem")

    /// The folder that holds the lock files.
    public let folder: URL

    /// - Parameter temporaryRoot: `AppPaths.temporaryRoot` of this process.
    public init(temporaryRoot: URL) {
        folder = temporaryRoot.appending(path: "Locks", directoryHint: .isDirectory)
    }

    /// A held lock; releasing closes the file descriptor.
    public final class Held: Sendable {
        private let descriptor: Int32

        fileprivate init(descriptor: Int32) {
            self.descriptor = descriptor
        }

        deinit {
            close(descriptor)
        }
    }

    /// Whether any collection is being backed up right now by a process holding its lock, for example the
    /// command-line tool while the app launches. Takes and releases each lock once; it never waits.
    public func isAnyHeld() -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        for name in names where name.hasSuffix(".lock") {
            let path = folder.appending(path: name).path(percentEncoded: false)
            let descriptor = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            guard descriptor >= 0 else { continue }
            defer { close(descriptor) }
            if flock(descriptor, LOCK_EX | LOCK_NB) != 0, errno == EWOULDBLOCK { return true }
        }
        return false
    }

    /// Takes the lock for `collection` without waiting.
    /// - Returns: the held lock, or `nil` when another process holds it.
    /// - Throws: `writeFailed` when the lock file cannot be created.
    public func acquire(_ collection: CollectionID) throws(MacselectError) -> Held? {
        let folderPath = folder.path(percentEncoded: false)
        if mkdir(folderPath, 0o700) != 0, errno != EEXIST {
            throw .writeFailed(path: folderPath, detail: "cannot create the lock folder (errno \(errno))")
        }
        let path = folder.appending(path: "\(collection).lock").path(percentEncoded: false)
        let descriptor = open(path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            throw .writeFailed(path: path, detail: "cannot open the lock file (errno \(errno))")
        }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            close(descriptor)
            if code == EWOULDBLOCK { return nil }
            throw .writeFailed(path: path, detail: "cannot lock (errno \(code))")
        }
        return Held(descriptor: descriptor)
    }
}
