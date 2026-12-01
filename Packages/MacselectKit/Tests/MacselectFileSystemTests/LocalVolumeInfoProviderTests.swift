import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectFileSystem

@Suite struct LocalVolumeInfoProviderTests {
    let provider = LocalVolumeInfoProvider()

    // MARK: Pure mapping

    @Test(arguments: [
        ("apfs", FileSystemKind.apfs), ("hfs", .hfsPlus), ("exfat", .exfat), ("msdos", .fat32), ("smbfs", .smb),
        ("nfs", .nfs), ("APFS", .apfs), ("afpfs", .other("afpfs")),
    ])
    func fileSystemTypeNames(typeName: String, expected: FileSystemKind) {
        #expect(LocalVolumeInfoProvider.fileSystemKind(typeName: typeName) == expected)
    }

    @Test func fat32HasTheFourGigabyteLimit() {
        #expect(LocalVolumeInfoProvider.fileSystemKind(typeName: "msdos").maximumFileSize == 4_294_967_295)
        #expect(LocalVolumeInfoProvider.fileSystemKind(typeName: "exfat").maximumFileSize == nil)
    }

    @Test func availableBytesPreferImportantUsageCapacity() {
        #expect(LocalVolumeInfoProvider.availableBytes(importantUsage: 900, statfsAvailable: 500) == 900)
        #expect(LocalVolumeInfoProvider.availableBytes(importantUsage: nil, statfsAvailable: 500) == 500)
        #expect(LocalVolumeInfoProvider.availableBytes(importantUsage: 0, statfsAvailable: 500) == 500)
        #expect(LocalVolumeInfoProvider.availableBytes(importantUsage: nil, statfsAvailable: -1) == 0)
    }

    // MARK: The test folder's own volume (read-only)

    @Test func volumeContainingTheTestFolderIsConsistent() async throws {
        try await TestDirectory.with { directory in
            let volume = try await provider.volume(containing: directory)

            // Firmlinks mean the mount point need not be a prefix of the path (`/var` → `/System/Volumes/Data`),
            // but every item of the folder lives on the same volume.
            let file = try TestFiles.file("probe.txt", in: directory)
            #expect(try await provider.volume(containing: file).mountPoint == volume.mountPoint)
            #expect(volume.mountPoint.path(percentEncoded: false).hasPrefix("/"))
            #expect(volume.totalBytes > 0)
            #expect(volume.availableBytes >= 0)
            #expect(!volume.isNetwork)
            #expect(!volume.name.isEmpty)
        }
    }

    @Test func missingPathThrowsVolumeNotFound() async throws {
        try await TestDirectory.with { directory in
            let error = await #expect(throws: MacselectError.self) {
                try await provider.volume(containing: directory.appending(path: "no/such/folder"))
            }
            guard case .volumeNotFound = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    // MARK: Stage 2

    @Test(.tags(.system), .enabled(if: SystemTests.isEnabled))
    func mountedVolumesIncludeTheStartupVolume() async throws {
        let volumes = await provider.mountedVolumes()
        let startup = try #require(volumes.first { $0.mountPoint.path(percentEncoded: false) == "/" })
        #expect(startup.fileSystem == .apfs)
        #expect(startup.isInternal)
        #expect(startup.uuid != nil)
    }
}
