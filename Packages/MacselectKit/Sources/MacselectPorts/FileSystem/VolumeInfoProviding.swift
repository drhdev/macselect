import Foundation
import MacselectModel

/// File system type of a volume, relevant for size limits (FAT32: 4 GB per file).
public enum FileSystemKind: Hashable, Sendable {
    case apfs
    case hfsPlus
    case exfat
    case fat32
    case smb
    case nfs
    case other(String)

    /// Largest single file the file system can hold, if limited.
    public var maximumFileSize: Int64? {
        self == .fat32 ? 4_294_967_295 : nil
    }

    /// Display name, e.g. for error messages.
    public var displayName: String {
        switch self {
        case .apfs: "APFS"
        case .hfsPlus: "Mac OS Extended"
        case .exfat: "exFAT"
        case .fat32: "FAT32"
        case .smb: "SMB"
        case .nfs: "NFS"
        case .other(let name): name
        }
    }
}

/// A mounted volume.
public struct VolumeInfo: Hashable, Sendable, Identifiable {
    public var id: URL { mountPoint }
    public var name: String
    /// Volume UUID; `nil` for network volumes.
    public var uuid: String?
    public var mountPoint: URL
    public var fileSystem: FileSystemKind
    public var availableBytes: Int64
    public var totalBytes: Int64
    public var isInternal: Bool
    public var isRemovable: Bool
    public var isNetwork: Bool

    public init(
        name: String,
        uuid: String?,
        mountPoint: URL,
        fileSystem: FileSystemKind,
        availableBytes: Int64,
        totalBytes: Int64,
        isInternal: Bool,
        isRemovable: Bool,
        isNetwork: Bool
    ) {
        self.name = name
        self.uuid = uuid
        self.mountPoint = mountPoint
        self.fileSystem = fileSystem
        self.availableBytes = availableBytes
        self.totalBytes = totalBytes
        self.isInternal = isInternal
        self.isRemovable = isRemovable
        self.isNetwork = isNetwork
    }
}

/// Information about volumes. Implemented by A5.
public protocol VolumeInfoProviding: Sendable {
    /// The volume containing `url`.
    func volume(containing url: URL) async throws(MacselectError) -> VolumeInfo
    func mountedVolumes() async -> [VolumeInfo]
}
