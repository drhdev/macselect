import DiskArbitration
import Foundation
import MacselectPorts

/// The parts of a DiskArbitration disk description macselect uses, as plain Swift values.
struct DiskDescription: Hashable, Sendable {
    /// Stable key for one disk object: BSD name, else the volume path.
    var identifier: String
    var volumePath: URL?
    var volumeName: String?
    var volumeUUID: String?
    /// `VolumeKind`, e.g. `apfs`, `msdos`, `smbfs`.
    var volumeKind: String?
    var isNetwork: Bool
    var isRemovable: Bool
    var isInternal: Bool

    init(
        identifier: String, volumePath: URL?, volumeName: String? = nil, volumeUUID: String? = nil,
        volumeKind: String? = nil, isNetwork: Bool = false, isRemovable: Bool = false, isInternal: Bool = false
    ) {
        self.identifier = identifier
        self.volumePath = volumePath
        self.volumeName = volumeName
        self.volumeUUID = volumeUUID
        self.volumeKind = volumeKind
        self.isNetwork = isNetwork
        self.isRemovable = isRemovable
        self.isInternal = isInternal
    }

    /// Reads the description of a disk object.
    init(disk: DADisk) {
        let values = (DADiskCopyDescription(disk) as? [String: Any]) ?? [:]
        func flag(_ key: CFString) -> Bool { (values[key as String] as? Bool) ?? false }
        let path = (values[kDADiskDescriptionVolumePathKey as String] as? URL)
        let uuid = values[kDADiskDescriptionVolumeUUIDKey as String].flatMap { value -> String? in
            guard CFGetTypeID(value as CFTypeRef) == CFUUIDGetTypeID() else { return nil }
            // The type ID was checked above, so this cast cannot fail.
            let cfUUID = unsafeDowncast(value as AnyObject, to: CFUUID.self)
            return CFUUIDCreateString(kCFAllocatorDefault, cfUUID) as String?
        }
        let bsdName = DADiskGetBSDName(disk).map { String(cString: $0) }
        self.init(
            identifier: bsdName ?? path?.path(percentEncoded: false) ?? "disk-\(CFHash(disk))",
            volumePath: path,
            volumeName: values[kDADiskDescriptionVolumeNameKey as String] as? String,
            volumeUUID: uuid,
            volumeKind: values[kDADiskDescriptionVolumeKindKey as String] as? String,
            isNetwork: flag(kDADiskDescriptionVolumeNetworkKey),
            isRemovable: flag(kDADiskDescriptionMediaRemovableKey) || flag(kDADiskDescriptionMediaEjectableKey),
            isInternal: flag(kDADiskDescriptionDeviceInternalKey))
    }

    /// A volume description from DiskArbitration alone. Free and total space are unknown here (`0`); the
    /// observer fills them from `VolumeInfoProviding` when it can.
    var volumeInfo: VolumeInfo? {
        guard let volumePath else { return nil }
        let fileSystem = Self.fileSystemKind(volumeKind ?? "")
        let network = isNetwork || fileSystem == .smb || fileSystem == .nfs
        return VolumeInfo(
            name: volumeName ?? volumePath.lastPathComponent,
            uuid: network ? nil : volumeUUID,
            mountPoint: volumePath,
            fileSystem: fileSystem,
            availableBytes: 0,
            totalBytes: 0,
            isInternal: !network && isInternal,
            isRemovable: isRemovable,
            isNetwork: network)
    }

    /// Maps DiskArbitration's volume kind; `msdos` covers FAT12/16/32.
    static func fileSystemKind(_ kind: String) -> FileSystemKind {
        switch kind.lowercased() {
        case "apfs": .apfs
        case "hfs": .hfsPlus
        case "exfat": .exfat
        case "msdos": .fat32
        case "smbfs": .smb
        case "nfs": .nfs
        default: .other(kind)
        }
    }
}
