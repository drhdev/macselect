import Foundation
import MacselectModel
import Testing

@testable import MacselectDestinations

@Suite("Share addresses")
struct ShareAddressTests {
    private func address(_ text: String) throws -> ShareAddress {
        try ShareAddress(url: #require(URL(string: text)))
    }

    @Test func smbSplitsShareAndSubfolder() throws {
        let address = try address("smb://NAS.local/backup/mac/daily")
        #expect(address.networkProtocol == .smb)
        #expect(address.host == "nas.local")
        #expect(address.shareComponents == ["backup"])
        #expect(address.subfolderComponents == ["mac", "daily"])
        #expect(address.mountURL.absoluteString == "smb://nas.local/backup")
        #expect(address.displayName == "nas.local/backup/mac/daily")
        #expect(address.probePort == 445)
    }

    @Test func nfsMountsTheWholeExportPath() throws {
        let address = try address("nfs://nas.local/volume1/backup")
        #expect(address.networkProtocol == .nfs)
        #expect(address.shareComponents == ["volume1", "backup"])
        #expect(address.subfolderComponents.isEmpty)
        #expect(address.mountURL.absoluteString == "nfs://nas.local/volume1/backup")
        #expect(address.probePort == 2049)
    }

    @Test func mountURLNeverContainsCredentials() throws {
        let address = try address("smb://tester:secret@nas.local:4450/backup")
        #expect(address.mountURL.absoluteString == "smb://nas.local:4450/backup")
        #expect(address.userInURL == "tester")
        #expect(address.probePort == 4450)
        #expect(!address.displayName.contains("secret"))
    }

    @Test func percentEncodedShareNamesAreDecodedAndReencoded() throws {
        let address = try address("smb://nas.local/My%20Backups/Mac%20mini")
        #expect(address.shareComponents == ["My Backups"])
        #expect(address.subfolderComponents == ["Mac mini"])
        #expect(address.mountURL.absoluteString == "smb://nas.local/My%20Backups")
    }

    @Test(arguments: [
        "afp://nas.local/backup", "smb:///backup", "smb://nas.local", "smb://nas.local/", "smb://nas.local/a/../b",
    ])
    func invalidAddressesAreRejected(_ text: String) throws {
        let url = try #require(URL(string: text))
        #expect(throws: MacselectError.self) { try ShareAddress(url: url) }
    }

    @Test func redactedRemovesUserAndPassword() throws {
        let url = try #require(URL(string: "smb://tester:secret@nas.local/backup?x=1"))
        #expect(ShareAddress.redacted(url) == "smb://nas.local/backup")
    }

    @Test(arguments: [
        ("nas", "nas"), ("NAS.local", "nas"), ("nas.local.", "nas"), ("My NAS._smb._tcp.local", "my-nas"),
        ("nas.example.com", "nas.example.com"),
    ])
    func hostKeysTreatLocalFormsAlike(_ host: String, _ key: String) {
        #expect(ShareAddress.hostKey(host) == key)
    }

    // MARK: Matching mounted shares

    @Test func smbShareMatchesCaseInsensitively() throws {
        let address = try address("smb://nas.local/Backup/mac")
        let source = try #require(
            MountSource(
                entry: MountEntry(
                    mountPoint: URL(filePath: "/Volumes/backup"), source: "//u@NAS/backup", fileSystemType: "smbfs")))
        #expect(address.remainder(below: source) == ["mac"])
    }

    @Test func bonjourHostFormMatches() throws {
        let address = try address("smb://nas.local/backup")
        let source = try #require(
            MountSource(
                entry: MountEntry(
                    mountPoint: URL(filePath: "/Volumes/backup"), source: "//u@nas._smb._tcp.local/backup",
                    fileSystemType: "smbfs")))
        #expect(address.remainder(below: source) == [])
    }

    @Test func otherShareOrHostDoesNotMatch() throws {
        let address = try address("smb://nas.local/backup")
        let otherShare = try #require(
            MountSource(
                entry: MountEntry(
                    mountPoint: URL(filePath: "/Volumes/media"), source: "//nas.local/media", fileSystemType: "smbfs")))
        let otherHost = try #require(
            MountSource(
                entry: MountEntry(
                    mountPoint: URL(filePath: "/Volumes/backup"), source: "//other/backup", fileSystemType: "smbfs")))
        #expect(address.remainder(below: otherShare) == nil)
        #expect(address.remainder(below: otherHost) == nil)
    }

    @Test func nfsParentExportMatchesWithRemainder() throws {
        let address = try address("nfs://nas.local/volume1/backup/mac")
        let parent = try #require(
            MountSource(
                entry: MountEntry(
                    mountPoint: URL(filePath: "/Volumes/volume1"), source: "nas.local:/volume1", fileSystemType: "nfs"))
        )
        #expect(address.remainder(below: parent) == ["backup", "mac"])
    }

    @Test func nfsPathsAreCaseSensitive() throws {
        let address = try address("nfs://nas.local/volume1/backup")
        let other = try #require(
            MountSource(
                entry: MountEntry(
                    mountPoint: URL(filePath: "/Volumes/x"), source: "nas.local:/Volume1/backup", fileSystemType: "nfs")
            ))
        #expect(address.remainder(below: other) == nil)
    }

    @Test func protocolsMustMatch() throws {
        let address = try address("nfs://nas.local/backup")
        let smb = try #require(
            MountSource(
                entry: MountEntry(
                    mountPoint: URL(filePath: "/Volumes/backup"), source: "//nas.local/backup", fileSystemType: "smbfs")
            ))
        #expect(address.remainder(below: smb) == nil)
    }
}
