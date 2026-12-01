import Foundation
import Testing

@testable import MacselectDestinations

@Suite("Mount table sources")
struct MountSourceTests {
    private func source(_ text: String, type: String) -> MountSource? {
        MountSource(entry: MountEntry(mountPoint: URL(filePath: "/Volumes/x"), source: text, fileSystemType: type))
    }

    @Test func smbWithUser() throws {
        let source = try #require(source("//tester@nas.local/backup", type: "smbfs"))
        #expect(source.networkProtocol == .smb)
        #expect(source.hostKey == "nas")
        #expect(source.components == ["backup"])
    }

    @Test func smbWithDomainPortAndEncodedShare() throws {
        let source = try #require(source("//HOME;tester@nas.local:445/My%20Backups", type: "smbfs"))
        #expect(source.hostKey == "nas")
        #expect(source.components == ["My Backups"])
    }

    @Test func smbWithoutUser() throws {
        let source = try #require(source("//192.168.1.5/backup", type: "smbfs"))
        #expect(source.hostKey == "192.168.1.5")
    }

    @Test func nfs() throws {
        let source = try #require(source("nas.local:/volume1/backup", type: "nfs"))
        #expect(source.networkProtocol == .nfs)
        #expect(source.hostKey == "nas")
        #expect(source.components == ["volume1", "backup"])
    }

    @Test(arguments: [("/dev/disk4s1", "apfs"), ("nas/backup", "smbfs"), ("nas.local", "nfs"), ("//nas", "smbfs")])
    func otherEntriesAreIgnored(_ text: String, _ type: String) {
        #expect(source(text, type: type) == nil)
    }
}
