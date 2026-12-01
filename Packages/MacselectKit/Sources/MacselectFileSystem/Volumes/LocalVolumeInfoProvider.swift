import Darwin
import Foundation
import MacselectModel
import MacselectPorts

/// Describes mounted volumes with `statfs(2)` and volume resource values. Read-only.
public struct LocalVolumeInfoProvider: VolumeInfoProviding {
    static let volumeKeys: [URLResourceKey] = [
        .volumeNameKey, .volumeUUIDStringKey, .volumeIsInternalKey, .volumeIsRemovableKey,
        .volumeIsEjectableKey, .volumeIsLocalKey, .volumeAvailableCapacityForImportantUsageKey,
    ]

    /// Creates a provider. It holds no state.
    public init() {}

    // MARK: VolumeInfoProviding

    /// The volume that holds `url`. Throws `volumeNotFound` when the path does not exist.
    public func volume(containing url: URL) async throws(MacselectError) -> VolumeInfo {
        let path = FileSystemFailure.path(of: url)
        guard let info = Self.describeVolume(at: path) else { throw .volumeNotFound(name: path) }
        return info
    }

    /// All visible mounted volumes, sorted by mount point.
    public func mountedVolumes() async -> [VolumeInfo] {
        let mountPoints =
            FileManager.default.mountedVolumeURLs(
                includingResourceValuesForKeys: Self.volumeKeys, options: [.skipHiddenVolumes]) ?? []
        return mountPoints.compactMap { Self.describeVolume(at: FileSystemFailure.path(of: $0)) }
            .sorted { $0.mountPoint.path(percentEncoded: false) < $1.mountPoint.path(percentEncoded: false) }
    }

    // MARK: Helpers

    private static func describeVolume(at path: String) -> VolumeInfo? {
        var system = statfs()
        guard statfs(path, &system) == 0 else { return nil }
        let typeName = Self.string(from: system.f_fstypename)
        let mountPath = Self.string(from: system.f_mntonname)
        let mountPoint = URL(filePath: mountPath, directoryHint: .isDirectory)
        let values = try? mountPoint.resourceValues(forKeys: Set(volumeKeys))

        let kind = fileSystemKind(typeName: typeName)
        let blockSize = Int64(system.f_bsize)
        let statfsAvailable = Int64(clamping: system.f_bavail) * blockSize
        let isLocal = values?.volumeIsLocal ?? (system.f_flags & UInt32(MNT_LOCAL) != 0)
        let isNetwork = !isLocal || kind == .smb || kind == .nfs
        return VolumeInfo(
            name: values?.volumeName ?? mountPoint.lastPathComponent,
            uuid: isNetwork ? nil : values?.volumeUUIDString,
            mountPoint: mountPoint,
            fileSystem: kind,
            availableBytes: availableBytes(
                importantUsage: values?.volumeAvailableCapacityForImportantUsage, statfsAvailable: statfsAvailable),
            totalBytes: Int64(clamping: system.f_blocks) * blockSize,
            isInternal: !isNetwork && (values?.volumeIsInternal ?? false),
            isRemovable: values?.volumeIsRemovable == true || values?.volumeIsEjectable == true,
            isNetwork: isNetwork)
    }

    /// Maps the `f_fstypename` of `statfs`. `msdos` covers FAT12/16/32, which share the 4 GB file limit.
    static func fileSystemKind(typeName: String) -> FileSystemKind {
        switch typeName.lowercased() {
        case "apfs": .apfs
        case "hfs": .hfsPlus
        case "exfat": .exfat
        case "msdos": .fat32
        case "smbfs": .smb
        case "nfs": .nfs
        default: .other(typeName)
        }
    }

    /// Prefers the capacity APFS offers for important data (it includes purgeable space) when known.
    static func availableBytes(importantUsage: Int64?, statfsAvailable: Int64) -> Int64 {
        if let importantUsage, importantUsage > 0 { return importantUsage }
        return max(statfsAvailable, 0)
    }

    private static func string<Tuple>(from tuple: Tuple) -> String {
        withUnsafeBytes(of: tuple) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}
