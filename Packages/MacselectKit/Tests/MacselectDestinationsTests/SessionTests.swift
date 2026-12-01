import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Synchronization
import Testing

@testable import MacselectDestinations

@Suite("Destination session: transfer, space and retention")
struct SessionTests {
    private let marker = Data("1".utf8)

    private func makeSession(_ fixture: ResolverFixture) async throws -> ManagedDestinationSession {
        await fixture.mountUSB()
        return try await fixture.resolver.prepareSession(
            Destination(
                kind: .removableVolume(volumeUUID: ResolverFixture.usbUUID, subfolder: "backups", ejectAfterRun: false))
        )
    }

    @Test func existingFilesEvaluateTheMarker() async throws {
        let fixture = ResolverFixture()
        let session = try await makeSession(fixture)
        await fixture.fileSystem.addFile("/Volumes/USB/backups/a.dmg", size: 10)
        await fixture.fileSystem.addFile("/Volumes/USB/backups/b.dmg", size: 20)
        await fixture.fileSystem.addFile("/Volumes/USB/backups/c.dmg.partial", size: 5)
        await fixture.fileSystem.addDirectory("/Volumes/USB/backups/folder")
        try await fixture.fileSystem.setExtendedAttribute(
            ImageMarker.attributeName, value: marker, at: URL(filePath: "/Volumes/USB/backups/a.dmg"))
        try await fixture.fileSystem.setExtendedAttribute(
            ImageMarker.attributeName, value: marker, at: URL(filePath: "/Volumes/USB/backups/c.dmg.partial"))
        let files = try await session.existingFiles()
        #expect(files.map(\.name).sorted() == ["a.dmg", "b.dmg", "c.dmg.partial"])
        #expect(files.filter(\.isMacselectImage).map(\.name) == ["a.dmg"])
    }

    @Test func transferWritesPartialThenRenames() async throws {
        let fixture = ResolverFixture()
        let session = try await makeSession(fixture)
        await fixture.fileSystem.addFile("/tmp/image.dmg", contents: Data("image".utf8))
        let progress = ProgressRecorder()
        let result = try await session.transferImage(
            at: URL(filePath: "/tmp/image.dmg"), as: "Keys.dmg", marker: marker, progress: { progress.add($0) })
        #expect(result.bytes == 5)
        #expect(await fixture.fileSystem.contents(of: "/Volumes/USB/backups/Keys.dmg") == Data("image".utf8))
        #expect(!(await fixture.fileSystem.itemExists(at: session.partialURL(for: "Keys.dmg"))))
        let attribute = try await fixture.fileSystem.extendedAttribute(
            ImageMarker.attributeName, at: URL(filePath: "/Volumes/USB/backups/Keys.dmg"))
        #expect(attribute == marker)
        #expect(progress.values == [5])
    }

    @Test func failedRenameLeavesNoPartial() async throws {
        let fixture = ResolverFixture()
        let session = try await makeSession(fixture)
        await fixture.fileSystem.addFile("/tmp/image.dmg", contents: Data("image".utf8))
        await fixture.fileSystem.failOperations(at: "/Volumes/USB/backups/Keys.dmg")
        await #expect(throws: MacselectError.self) {
            _ = try await session.transferImage(
                at: URL(filePath: "/tmp/image.dmg"), as: "Keys.dmg", marker: nil, progress: { _ in })
        }
        #expect(await fixture.fileSystem.allPaths(below: "/Volumes/USB/backups").isEmpty)
    }

    @Test func foreignFileWithSameNameIsNotReplaced() async throws {
        let fixture = ResolverFixture()
        let session = try await makeSession(fixture)
        await fixture.fileSystem.addFile("/tmp/image.dmg", contents: Data("image".utf8))
        await fixture.fileSystem.addFile("/Volumes/USB/backups/Keys.dmg", contents: Data("mine".utf8))
        await #expect(throws: MacselectError.self) {
            _ = try await session.transferImage(
                at: URL(filePath: "/tmp/image.dmg"), as: "Keys.dmg", marker: marker, progress: { _ in })
        }
        #expect(await fixture.fileSystem.contents(of: "/Volumes/USB/backups/Keys.dmg") == Data("mine".utf8))
    }

    @Test func invalidNameIsRefusedBeforeCopying() async throws {
        let fixture = ResolverFixture()
        let session = try await makeSession(fixture)
        await fixture.fileSystem.addFile("/tmp/image.dmg", contents: Data("image".utf8))
        await #expect(throws: MacselectError.self) {
            _ = try await session.transferImage(
                at: URL(filePath: "/tmp/image.dmg"), as: "../Keys.dmg", marker: nil, progress: { _ in })
        }
        #expect(await fixture.fileSystem.allPaths(below: "/Volumes/USB/backups").isEmpty)
    }

    @Test func spaceCheck() async throws {
        let fixture = ResolverFixture()
        let session = try await makeSession(fixture)
        #expect(try await session.availableBytes() == 64_000_000_000)
        try await session.ensureSpace(for: 1_000)
        await #expect(throws: MacselectError.insufficientSpace(volume: "USB", missingBytes: 1_000_000_000)) {
            try await session.ensureSpace(for: 65_000_000_000)
        }
    }

    @Test func retentionDeletesOnlyMarkedImages() async throws {
        let fixture = ResolverFixture()
        let session = try await makeSession(fixture)
        for name in ["old.dmg", "unmarked.dmg"] {
            await fixture.fileSystem.addFile("/Volumes/USB/backups/\(name)", size: 1)
        }
        await fixture.fileSystem.addFile("/Volumes/USB/other.dmg", size: 1)
        try await fixture.fileSystem.setExtendedAttribute(
            ImageMarker.attributeName, value: marker, at: URL(filePath: "/Volumes/USB/backups/old.dmg"))
        try await fixture.fileSystem.setExtendedAttribute(
            ImageMarker.attributeName, value: marker, at: URL(filePath: "/Volumes/USB/other.dmg"))
        // A planner (or a bug) that claims every file is a macselect image must still not delete foreign files.
        let claimed =
            ["old.dmg", "unmarked.dmg"].map {
                DestinationFile(
                    url: URL(filePath: "/Volumes/USB/backups/\($0)"), name: $0, size: 1, creationDate: nil,
                    isMacselectImage: true)
            } + [
                DestinationFile(
                    url: URL(filePath: "/Volumes/USB/other.dmg"), name: "other.dmg", size: 1, creationDate: nil,
                    isMacselectImage: true)
            ]
        let deleted = try await session.deleteImages(claimed)
        #expect(deleted.map(\.name) == ["old.dmg"])
        #expect(await fixture.fileSystem.itemExists(at: URL(filePath: "/Volumes/USB/backups/unmarked.dmg")))
        #expect(await fixture.fileSystem.itemExists(at: URL(filePath: "/Volumes/USB/other.dmg")))
        #expect(!(await fixture.fileSystem.itemExists(at: URL(filePath: "/Volumes/USB/backups/old.dmg"))))
    }
}

/// Collects progress values from a `@Sendable` callback.
final class ProgressRecorder: Sendable {
    private let storage = Mutex<[Int64]>([])

    func add(_ value: Int64) {
        storage.withLock { $0.append(value) }
    }

    var values: [Int64] { storage.withLock { $0 } }
}
