import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@Suite("CollectionEditing")
struct CollectionEditingTests {
    @Test func uniqueNameCountsUpCaseInsensitively() {
        #expect(CollectionEditing.uniqueName("Docs", existing: []) == "Docs")
        #expect(CollectionEditing.uniqueName("Docs", existing: ["docs"]) == "Docs 2")
        #expect(CollectionEditing.uniqueName("Docs", existing: ["Docs", "Docs 2", "Docs 3"]) == "Docs 4")
    }

    @Test func duplicateGetsNewIdentifiersAndKeepsContent() {
        let original = SampleCollections.enpass
        let copy = CollectionEditing.duplicate(original, name: "Enpass Copy", existing: [original])
        #expect(copy.id != original.id)
        #expect(copy.name == "Enpass Copy")
        #expect(copy.tree == original.tree)
        #expect(copy.triggers == original.triggers)
        #expect(copy.destinations.count == original.destinations.count)
        #expect(Set(copy.destinations.map(\.id)).isDisjoint(with: original.destinations.map(\.id)))
        #expect(copy.destinations.map(\.kind) == original.destinations.map(\.kind))
    }

    @Test func networkShareURLIsBuiltFromFields() {
        let smb = CollectionEditing.networkShareURL(protocol: .smb, host: " nas.local ", path: "/backup/")
        #expect(smb?.absoluteString == "smb://nas.local/backup")
        let nfs = CollectionEditing.networkShareURL(protocol: .nfs, host: "nas.local", path: "volume1/backup")
        #expect(nfs?.absoluteString == "nfs://nas.local/volume1/backup")
    }

    @Test(arguments: [("", "backup"), ("nas.local", ""), ("nas local", "backup"), ("nas/x", "backup")])
    func networkShareURLRejectsInvalidFields(host: String, path: String) {
        #expect(CollectionEditing.networkShareURL(protocol: .smb, host: host, path: path) == nil)
    }

    @Test func nfsDestinationHasNoUserName() throws {
        let nfsURL = try #require(URL(string: "nfs://nas.local/volume1/backup"))
        let nfs = CollectionEditing.networkDestination(url: nfsURL, username: "enrico")
        #expect(nfs.kind == .networkShare(url: nfsURL, username: nil))
        let smbURL = try #require(URL(string: "smb://nas.local/backup"))
        let smb = CollectionEditing.networkDestination(url: smbURL, username: " enrico ")
        #expect(smb.kind == .networkShare(url: smbURL, username: "enrico"))
        #expect(smb.networkProtocol == .smb)
    }

    @Test func driveDestinationNeedsVolumeUUID() {
        var drive = VolumeInfo(
            name: "KEY-01", uuid: "U1", mountPoint: URL(filePath: "/Volumes/KEY-01"), fileSystem: .exfat,
            availableBytes: 1, totalBytes: 2, isInternal: false, isRemovable: true, isNetwork: false)
        let destination = CollectionEditing.destination(forDrive: drive)
        #expect(destination?.volumeUUID == "U1")
        drive.uuid = nil
        #expect(CollectionEditing.destination(forDrive: drive) == nil)
    }

    @Test func containsComparesTargetsNotIdentifiers() {
        let existing = [Destination(kind: .localFolder(SourceRef(path: "~/Backups")))]
        #expect(
            CollectionEditing.contains(existing, sameAs: Destination(kind: .localFolder(SourceRef(path: "~/Backups")))))
        #expect(
            !CollectionEditing.contains(existing, sameAs: Destination(kind: .localFolder(SourceRef(path: "~/Other")))))
    }

    @Test func ejectAfterRunChangesOnlyDrives() {
        let drive = Destination(kind: .removableVolume(volumeUUID: "U", subfolder: "m", ejectAfterRun: false))
        let changed = CollectionEditing.settingEjectAfterRun(true, of: drive)
        #expect(changed.kind == .removableVolume(volumeUUID: "U", subfolder: "m", ejectAfterRun: true))
        #expect(changed.id == drive.id)
        let folder = Destination(kind: .localFolder(SourceRef(path: "~/Backups")))
        #expect(CollectionEditing.settingEjectAfterRun(true, of: folder) == folder)
    }
}
