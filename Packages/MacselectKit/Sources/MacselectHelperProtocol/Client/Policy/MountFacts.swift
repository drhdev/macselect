import Darwin

/// What the kernel and IOKit report about the folder the app named as mount point.
///
/// Gathered from an open descriptor of that folder (`fstatfs`, `F_GETPATH`), so the facts and the later
/// copy refer to the same mounted volume even if someone renames folders in between.
public struct MountFacts: Hashable, Sendable {
    /// Path of the opened folder (`F_GETPATH`).
    public var openedPath: String
    /// Where the volume of that folder is mounted (`f_mntonname`).
    public var mountedOnName: String
    /// Device of the volume (`f_mntfromname`), e.g. `/dev/disk7s1`.
    public var mountedFromName: String
    /// File system type (`f_fstypename`), e.g. `apfs`.
    public var fileSystemType: String
    /// User who mounted the volume (`f_owner`).
    public var ownerUID: uid_t
    /// Mount flags (`f_flags`).
    public var flags: UInt32
    /// Backing file of the disk image (IOKit `image-path`); `nil` if the volume is no disk image.
    public var imagePath: String?
    /// Facts about the folder that contains the mount point (the app's `-mountrandom` root).
    public var mountRoot: FileOwnership?

    /// Creates the facts from explicit values.
    public init(
        openedPath: String, mountedOnName: String, mountedFromName: String, fileSystemType: String, ownerUID: uid_t,
        flags: UInt32, imagePath: String?, mountRoot: FileOwnership?
    ) {
        self.openedPath = openedPath
        self.mountedOnName = mountedOnName
        self.mountedFromName = mountedFromName
        self.fileSystemType = fileSystemType
        self.ownerUID = ownerUID
        self.flags = flags
        self.imagePath = imagePath
        self.mountRoot = mountRoot
    }
}
