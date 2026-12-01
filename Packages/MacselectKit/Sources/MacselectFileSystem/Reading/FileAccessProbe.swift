import Darwin
import Foundation
import MacselectPorts

/// Decides whether the current user can read an item and, if not, why (concept §12.5).
///
/// Privacy protection (TCC) answers `open` with `EPERM`, plain permissions with `EACCES`, and items
/// protected by System Integrity Protection carry the `SF_RESTRICTED` flag.
enum FileAccessProbe {
    /// Facts about an item that has been checked with `lstat` and `open`.
    struct Observation: Hashable, Sendable {
        /// `nil` when opening for reading succeeded.
        var openError: Int32?
        var ownerID: uid_t
        var flags: UInt32
    }

    /// Classifies an observation. Pure, so it is tested without special files.
    static func classify(_ observation: Observation, currentUserID: uid_t) -> FileAccess {
        guard let openError = observation.openError else { return .readable }
        if observation.flags & UInt32(SF_RESTRICTED) != 0 { return .systemProtected }
        switch openError {
        case EPERM:
            return .needsFullDiskAccess
        case EACCES where observation.ownerID == 0 && currentUserID != 0:
            return .needsRoot
        default:
            return .noAccess
        }
    }

    /// Checks one item on disk, read-only.
    /// - Parameters:
    ///   - path: the item to check.
    ///   - followsLinks: when `false`, a symbolic link counts as readable, because the link itself is backed up.
    /// - Returns: `nil` when the item does not exist.
    static func probe(path: String, followsLinks: Bool = false) -> FileAccess? {
        var status = stat()
        let result = followsLinks ? stat(path, &status) : lstat(path, &status)
        guard result == 0 else { return nil }
        if status.st_mode & S_IFMT == S_IFLNK { return .readable }
        let descriptor = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC | (followsLinks ? 0 : O_NOFOLLOW))
        let openError: Int32? = descriptor >= 0 ? nil : errno
        if descriptor >= 0 { close(descriptor) }
        let observation = Observation(openError: openError, ownerID: status.st_uid, flags: status.st_flags)
        return classify(observation, currentUserID: getuid())
    }
}
