import Darwin

/// Decides whether a mount point is an image macselect attached for the calling user (concept §12.5).
///
/// macselect attaches its images with `hdiutil attach -nobrowse -mountrandom <mount root> -owners on`, the
/// mount root being a `0700` folder of the user below `AppPaths` (E20). The helper accepts a target only if
/// all of the following hold, so root never writes onto a system volume, an external drive or a share:
///
/// 1. The named folder is exactly the root of a mounted volume (`F_GETPATH` equals `f_mntonname`).
/// 2. The volume is backed by a disk image (IOKit `image-path`) of type `.sparseimage` or `.sparsebundle`,
///    the formats the run pipeline creates.
/// 3. It is a local, writable `apfs` or `hfs` volume, not the root file system, mounted `nobrowse`.
/// 4. The calling user mounted it (`f_owner`), and the caller is not root.
/// 5. Its mount point is not below `/Volumes` and its parent folder belongs to the caller and is not
///    writable by group or others, as the `-mountrandom` root created by the disk image adapter is.
public enum MountedImagePolicy {
    public static let allowedFileSystems: Set<String> = ["apfs", "hfs"]
    public static let allowedImageExtensions: Set<String> = ["sparseimage", "sparsebundle"]

    /// Checks the facts.
    /// - Parameters:
    ///   - facts: gathered by `MountInspector`.
    ///   - callerUID: effective user of the XPC caller.
    /// - Throws: `notAMacselectImage` naming the broken rule.
    public static func check(_ facts: MountFacts, callerUID: uid_t) throws(HelperFailure) {
        func reject(_ detail: String) -> HelperFailure {
            HelperFailure(.notAMacselectImage, path: facts.openedPath, detail: detail)
        }
        guard callerUID != 0 else { throw reject("caller runs as root") }
        guard facts.openedPath == facts.mountedOnName, facts.mountedOnName != "/" else {
            throw reject("not the root of a mounted volume")
        }
        guard !facts.mountedOnName.hasPrefix("/Volumes/") else { throw reject("mounted below /Volumes") }
        guard facts.mountedFromName.hasPrefix("/dev/disk") else { throw reject("not a disk device") }
        guard allowedFileSystems.contains(facts.fileSystemType) else { throw reject("unexpected file system") }
        guard facts.flags & UInt32(MNT_ROOTFS) == 0 else { throw reject("root file system") }
        guard facts.flags & UInt32(MNT_LOCAL) != 0 else { throw reject("not a local volume") }
        guard facts.flags & UInt32(MNT_RDONLY) == 0 else { throw reject("read-only volume") }
        guard facts.flags & UInt32(MNT_DONTBROWSE) != 0 else { throw reject("not mounted nobrowse") }
        guard facts.ownerUID == callerUID else { throw reject("mounted by another user") }
        guard let imagePath = facts.imagePath, isMacselectImageFile(imagePath) else {
            throw reject("not backed by a macselect sparse image")
        }
        guard let root = facts.mountRoot, root.kind == .directory, root.ownerUID == callerUID,
            !root.isWritableByOthers
        else { throw reject("mount root is not a private folder of the caller") }
    }

    /// Whether the backing file has one of the extensions the run pipeline creates.
    static func isMacselectImageFile(_ path: String) -> Bool {
        let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
        guard trimmed.hasPrefix("/"), let dot = trimmed.lastIndex(of: "."),
            !trimmed[dot...].contains("/")
        else { return false }
        return allowedImageExtensions.contains(String(trimmed[trimmed.index(after: dot)...]))
    }
}
