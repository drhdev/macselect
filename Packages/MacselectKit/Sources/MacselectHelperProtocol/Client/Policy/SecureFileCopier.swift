import CryptoKit
import Darwin
import Foundation

/// Copies one allowlisted file into the open mount point without ever following a symbolic link.
///
/// The image belongs to the user, so its content is untrusted from root's point of view: a folder in it
/// could be a link to `/etc`. Every target component is therefore opened relative to the previous one with
/// `O_NOFOLLOW`, must stay on the image's device and the file is created with `O_EXCL`. The source is
/// opened with `O_NOFOLLOW`, must be a regular file with a single hard link and its open descriptor is
/// checked against the allowlist again. Content is streamed through a fixed buffer and hashed on the way.
public enum SecureFileCopier {
    /// 1 MiB buffer (CLAUDE.md 3a).
    public static let bufferSize = 1 << 20

    /// Copies one file.
    /// - Parameters:
    ///   - resolvedSource: the source path after `SourceAuthorization.authorize`.
    ///   - authorization: re-checks the path of the open source descriptor.
    ///   - item: target components below the image root.
    ///   - mount: the open, already checked mount point.
    ///   - folderOwner: owner for folders the helper has to create (the caller).
    /// - Returns: target path, size and SHA-256 of the copied content.
    /// - Throws: `pathNotAllowlisted` or `copyFailed`; a partial target is removed.
    public static func copy(
        resolvedSource: String, authorization: SourceAuthorization, item: HelperCopyRequest.Item,
        into mount: borrowing OpenMount, folderOwner: uid_t
    ) throws(HelperFailure) -> HelperCopyResult {
        let source = try openSource(resolvedSource, requested: item.sourcePath, authorization: authorization)
        defer { close(source) }
        var mountStatus = stat()
        guard fstat(mount.descriptor, &mountStatus) == 0 else { throw failure(item.targetPath, "mount point gone") }

        guard let name = item.targetComponents.last else { throw failure(item.targetPath, "empty target") }
        let folder = try openFolder(
            item.targetComponents.dropLast(), below: mount.descriptor, device: mountStatus.st_dev,
            owner: folderOwner, target: item.targetPath)
        defer { if folder != mount.descriptor { close(folder) } }

        try removeExistingFile(named: name, in: folder, target: item.targetPath)
        let target = openat(folder, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard target >= 0 else { throw failure(item.targetPath, "cannot create (errno \(errno))") }
        defer { close(target) }
        do throws(HelperFailure) {
            try requireSameDevice(target, device: mountStatus.st_dev, target: item.targetPath)
            let (bytes, digest) = try stream(from: source, to: target, target: item.targetPath)
            // Owner, mode, dates, ACL and extended attributes as on the source (images use `-owners on`).
            guard fcopyfile(source, target, nil, copyfile_flags_t(COPYFILE_METADATA)) == 0 else {
                throw failure(item.targetPath, "cannot copy metadata (errno \(errno))")
            }
            return HelperCopyResult(targetPath: item.targetPath, bytes: bytes, sha256: digest)
        } catch {
            _ = unlinkat(folder, name, 0)
            throw error
        }
    }

    // MARK: - Source

    private static func openSource(
        _ resolved: String, requested: String, authorization: SourceAuthorization
    ) throws(HelperFailure) -> Int32 {
        let descriptor = open(resolved, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw HelperFailure(.copyFailed, path: requested, detail: "cannot open source (errno \(errno))")
        }
        guard let facts = FileOwnership.of(descriptor: descriptor), facts.kind == .regularFile,
            facts.linkCount == 1
        else {
            close(descriptor)
            throw HelperFailure(.copyFailed, path: requested, detail: "source is not a plain file")
        }
        guard let openedPath = MountInspector.path(of: descriptor), authorization.isAllowed(resolved: openedPath) else {
            close(descriptor)
            throw HelperFailure(.pathNotAllowlisted, path: requested, detail: "source changed while opening")
        }
        return descriptor
    }

    // MARK: - Target

    /// Walks (and if needed creates) the target folders. Returns `root` itself for an empty path.
    private static func openFolder(
        _ components: ArraySlice<String>, below root: Int32, device: dev_t, owner: uid_t, target: String
    ) throws(HelperFailure) -> Int32 {
        var current = root
        for component in components {
            var next = openat(current, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            if next < 0, errno == ENOENT {
                if mkdirat(current, component, 0o755) == 0 {
                    _ = fchownat(current, component, owner, gid_t.max, AT_SYMLINK_NOFOLLOW)
                }
                next = openat(current, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            }
            let code = errno
            if current != root { close(current) }
            guard next >= 0 else { throw failure(target, "cannot open folder \(component) (errno \(code))") }
            current = next
            do throws(HelperFailure) {
                try requireSameDevice(current, device: device, target: target)
            } catch {
                close(current)
                throw error
            }
        }
        return current
    }

    private static func removeExistingFile(named name: String, in folder: Int32, target: String) throws(HelperFailure) {
        var status = stat()
        guard fstatat(folder, name, &status, AT_SYMLINK_NOFOLLOW) == 0 else {
            guard errno == ENOENT else { throw failure(target, "cannot inspect target (errno \(errno))") }
            return
        }
        guard status.st_mode & S_IFMT != S_IFDIR else { throw failure(target, "target is a folder") }
        // Removes a file or a link itself, never what a link points to.
        guard unlinkat(folder, name, 0) == 0 else { throw failure(target, "cannot replace target (errno \(errno))") }
    }

    private static func requireSameDevice(_ descriptor: Int32, device: dev_t, target: String) throws(HelperFailure) {
        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_dev == device else {
            throw failure(target, "target leaves the image")
        }
    }

    // MARK: - Content

    private static func stream(from source: Int32, to target: Int32, target path: String) throws(HelperFailure) -> (
        Int64, String
    ) {
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bufferSize, alignment: 16)
        defer { buffer.deallocate() }
        guard let base = buffer.baseAddress else { throw failure(path, "no buffer") }
        var hasher = SHA256()
        var total: Int64 = 0
        while true {
            if Task.isCancelled { throw failure(path, "cancelled") }
            let count = read(source, base, bufferSize)
            if count == 0 { break }
            guard count > 0 else {
                if errno == EINTR { continue }
                throw failure(path, "read failed (errno \(errno))")
            }
            let chunk = UnsafeRawBufferPointer(start: base, count: count)
            hasher.update(bufferPointer: chunk)
            var written = 0
            while written < count {
                let result = write(target, base.advanced(by: written), count - written)
                guard result > 0 else {
                    if result < 0, errno == EINTR { continue }
                    throw failure(path, "write failed (errno \(errno))")
                }
                written += result
            }
            total += Int64(count)
        }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return (total, digest)
    }

    private static func failure(_ target: String, _ detail: String) -> HelperFailure {
        HelperFailure(.copyFailed, path: target, detail: detail)
    }
}
