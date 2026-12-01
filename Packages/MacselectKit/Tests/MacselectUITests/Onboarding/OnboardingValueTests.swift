import Foundation
import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectUI

@Suite("Setup assistant values")
struct OnboardingValueTests {
    private let home = URL(filePath: "/Users/preview", directoryHint: .isDirectory)

    @Test(
        arguments: [
            ("", "", nil, PasswordValidation.empty),
            ("abc", "abc", PasswordStrength.weak, .tooWeak),
            ("abcdefghij", "abcdefghik", PasswordStrength.fair, .mismatch),
            ("abcdefghij", "abcdefghij", PasswordStrength.fair, .acceptable),
        ] as [(String, String, PasswordStrength?, PasswordValidation)])
    func passwordValidation(
        password: String, confirmation: String, strength: PasswordStrength?, expected: PasswordValidation
    ) {
        #expect(
            PasswordValidation.check(password: password, confirmation: confirmation, strength: strength) == expected)
    }

    @Test func removableDriveBecomesVolumeDestination() {
        let volume = VolumeInfo(
            name: "KEY-01", uuid: "UUID-1", mountPoint: URL(filePath: "/Volumes/KEY-01"), fileSystem: .exfat,
            availableBytes: 1, totalBytes: 2, isInternal: false, isRemovable: true, isNetwork: false)
        let destination = OnboardingDestinationChoice.volume(volume).destination(
            shareName: "", username: "", home: home)
        #expect(
            destination?.kind
                == .removableVolume(volumeUUID: "UUID-1", subfolder: "macselect", ejectAfterRun: false))
    }

    @Test func folderIsStoredWithTilde() {
        let destination = OnboardingDestinationChoice.folder(home.appending(path: "Backups"))
            .destination(shareName: "", username: "", home: home)
        #expect(destination?.kind == .localFolder(SourceRef(path: "~/Backups")))
    }

    @Test func serverNeedsShareName() throws {
        let server = DiscoveredServer(name: "DiskStation", host: "diskstation.local", offersSMB: true)
        let choice = OnboardingDestinationChoice.server(server)
        #expect(choice.destination(shareName: " ", username: "", home: home) == nil)
        let destination = choice.destination(shareName: "backup/", username: "enrico", home: home)
        let expected = try #require(URL(string: "smb://diskstation.local/backup"))
        #expect(destination?.kind == .networkShare(url: expected, username: "enrico"))
        #expect(destination?.networkProtocol == .smb)
    }
}
