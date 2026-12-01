import Foundation
import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectDestinations

@Suite("Destination paths, space and retention guard")
struct DestinationPathTests {
    @Test func subfolderComponentsIgnoreEmptyParts() throws {
        #expect(try DestinationPath.components(ofSubfolder: "/macselect//daily/./") == ["macselect", "daily"])
        #expect(try DestinationPath.components(ofSubfolder: "").isEmpty)
    }

    @Test func subfolderMustNotLeaveTheDestination() {
        #expect(throws: MacselectError.self) { try DestinationPath.components(ofSubfolder: "a/../../etc") }
    }

    @Test func folderAppendsComponents() {
        let folder = DestinationPath.folder(URL(filePath: "/Volumes/USB"), appending: ["a b", "c"])
        #expect(DestinationPath.normalizedPath(folder) == "/Volumes/USB/a b/c")
    }

    @Test func volumeMountPointOfExternalPaths() {
        #expect(
            DestinationPath.volumeMountPoint(of: URL(filePath: "/Volumes/USB/backups")).map(
                DestinationPath.normalizedPath) == "/Volumes/USB")
        #expect(DestinationPath.volumeMountPoint(of: URL(filePath: "/Users/tester/Backups")) == nil)
        #expect(DestinationPath.volumeMountPoint(of: URL(filePath: "/Volumes")) == nil)
    }

    @Test(arguments: ["", ".", "..", "a/b", "image.dmg.partial", "image.DMG.PARTIAL"])
    func invalidImageNames(_ name: String) {
        #expect(throws: MacselectError.self) { try DestinationPath.validateImageName(name) }
    }

    @Test func validImageName() throws {
        try DestinationPath.validateImageName("Passwords 2026-12-01.dmg")
    }

    @Test func directChildren() {
        let folder = URL(filePath: "/Volumes/USB/backups", directoryHint: .isDirectory)
        #expect(DestinationPath.isDirectChild(URL(filePath: "/Volumes/USB/backups/a.dmg"), of: folder))
        #expect(!DestinationPath.isDirectChild(URL(filePath: "/Volumes/USB/backups/sub/a.dmg"), of: folder))
        #expect(!DestinationPath.isDirectChild(URL(filePath: "/Volumes/USB/backups/../a.dmg"), of: folder))
    }

    // MARK: Space

    @Test func missingBytes() {
        #expect(SpaceCheck.missingBytes(required: 100, available: 40) == 60)
        #expect(SpaceCheck.missingBytes(required: 100, available: 100) == nil)
        #expect(SpaceCheck.missingBytes(required: 100, available: -5) == 100)
        #expect(SpaceCheck.missingBytes(required: 0, available: 0) == nil)
    }

    // MARK: Retention guard

    private let folder = URL(filePath: "/Volumes/USB/backups", directoryHint: .isDirectory)

    private func file(_ path: String, marked: Bool = true) -> DestinationFile {
        let url = URL(filePath: path)
        return DestinationFile(
            url: url, name: url.lastPathComponent, size: 1, creationDate: nil, isMacselectImage: marked)
    }

    @Test func guardAcceptsMarkedImagesInTheFolder() {
        #expect(RetentionGuard.isCandidate(file("/Volumes/USB/backups/a.dmg"), in: folder))
    }

    @Test func guardRefusesEverythingElse() {
        let refused = [
            file("/Volumes/USB/backups/a.dmg", marked: false),
            file("/Volumes/USB/backups/a.dmg.partial"),
            file("/Volumes/USB/other/a.dmg"),
            file("/Volumes/USB/backups/sub/a.dmg"),
            DestinationFile(
                url: URL(filePath: "/Volumes/USB/backups/a.dmg"), name: "b.dmg", size: 1, creationDate: nil,
                isMacselectImage: true),
        ]
        let result = RetentionGuard.partition(refused + [file("/Volumes/USB/backups/b.dmg")], in: folder)
        #expect(result.candidates.map(\.name) == ["b.dmg"])
        #expect(result.refused.count == refused.count)
    }
}
