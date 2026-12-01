import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDestinations

extension Tag {
    /// Stage-2 tests that touch real volumes or the network. Disabled unless `SystemTests.isEnabled`.
    @Tag static var system: Self
}

/// A resolver wired to the in-memory file system and recording fakes.
struct ResolverFixture {
    static let home = URL(filePath: "/Users/tester", directoryHint: .isDirectory)
    static let usbUUID = "1A2B3C4D-0000-4000-8000-00000000ABCD"
    static let usbMountPoint = URL(filePath: "/Volumes/USB", directoryHint: .isDirectory)
    static let shareMountPoint = URL(filePath: "/Volumes/backup", directoryHint: .isDirectory)

    let fileSystem = InMemoryFileSystem()
    let volumes = FakeVolumeInfoProvider()
    let secrets: InMemorySecretStore
    let disks = FakeDiskController()
    let shares = FakeShareMounter()
    let mountTable = FakeMountTable()
    let probe = FakeProbe()
    let registry = MountRegistry()

    init(secrets: [SecretKey: SecretData] = [:]) {
        self.secrets = InMemorySecretStore(secrets: secrets)
    }

    var files: DestinationFileServices {
        DestinationFileServices(reader: fileSystem, writer: fileSystem, copier: fileSystem, volumes: volumes)
    }

    var resolver: SystemDestinationResolver {
        SystemDestinationResolver(
            files: files, secrets: secrets, bookmarks: nil, homeDirectory: Self.home, disks: disks, shares: shares,
            mountTable: mountTable, probe: probe, registry: registry)
    }

    static func volume(named name: String, at mountPoint: URL, uuid: String?, network: Bool = false) -> VolumeInfo {
        VolumeInfo(
            name: name, uuid: uuid, mountPoint: mountPoint, fileSystem: network ? .smb : .exfat,
            availableBytes: 64_000_000_000, totalBytes: 128_000_000_000, isInternal: false, isRemovable: !network,
            isNetwork: network)
    }

    /// Makes the USB drive appear as mounted (volume list and folder).
    func mountUSB() async {
        volumes.setVolumes([
            FakeVolumeInfoProvider.startupVolume,
            Self.volume(named: "USB", at: Self.usbMountPoint, uuid: Self.usbUUID),
        ])
        await fileSystem.addDirectory("/Volumes/USB")
    }

    /// Makes the share appear as mounted at `shareMountPoint` (volume list, folder and mount table).
    func mountShare(source: String = "//tester@nas.local/backup", type: String = "smbfs") async {
        volumes.setVolumes([
            FakeVolumeInfoProvider.startupVolume,
            Self.volume(named: "backup", at: Self.shareMountPoint, uuid: nil, network: true),
        ])
        await fileSystem.addDirectory("/Volumes/backup")
        mountTable.set([MountEntry(mountPoint: Self.shareMountPoint, source: source, fileSystemType: type)])
    }

    /// Lets the next share mount succeed and creates the mount point, as NetFS would.
    func allowShareMount() async {
        shares.succeed(at: Self.shareMountPoint)
        volumes.setVolumes([
            FakeVolumeInfoProvider.startupVolume,
            Self.volume(named: "backup", at: Self.shareMountPoint, uuid: nil, network: true),
        ])
        await fileSystem.addDirectory("/Volumes/backup")
    }
}
