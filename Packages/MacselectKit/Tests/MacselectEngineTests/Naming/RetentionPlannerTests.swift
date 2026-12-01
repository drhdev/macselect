import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("RetentionPlanner")
struct RetentionPlannerTests {
    let planner = RetentionPlanner()
    static let newFile = "Keys_2026-11-30_20-00.dmg"

    static func file(_ name: String, day: Int?, own: Bool = true) -> DestinationFile {
        DestinationFile(
            url: URL(filePath: "/Destinations/\(name)"), name: name, size: 1000,
            creationDate: day.map { Date(timeIntervalSince1970: TimeInterval($0) * 86_400) }, isMacselectImage: own)
    }

    /// Five older own images (days 1…5), the new one (day 6) and some foreign files.
    static func existing() -> [DestinationFile] {
        (1...5).map { (day: Int) in file("Keys_2026-11-0\(day)_20-00.dmg", day: day) } + [
            file(newFile, day: 6),
            file("Holiday.dmg", day: 0, own: false),
            file("Keys_2026-10-01_20-00.dmg", day: 0, own: false),
            file("Keys_2026-11-29_20-00.dmg.partial", day: 5),
            file("Keys.sparsebundle", day: 0),
        ]
    }

    @Test func keepLastKeepsNewFilePlusNewestOthers() {
        let deleted = planner.filesToDelete(existing: Self.existing(), newFile: Self.newFile, retention: .keepLast(3))
        #expect(
            deleted.map(\.name) == [
                "Keys_2026-11-01_20-00.dmg", "Keys_2026-11-02_20-00.dmg", "Keys_2026-11-03_20-00.dmg",
            ])
    }

    @Test func keepOnlyLatestDeletesAllOtherOwnImages() {
        let deleted = planner.filesToDelete(
            existing: Self.existing(), newFile: Self.newFile, retention: .keepOnlyLatest)
        #expect(deleted.count == 5)
        #expect(deleted.allSatisfy { $0.isMacselectImage && $0.name.hasSuffix(".dmg") })
    }

    @Test func keepAllDeletesNothing() {
        #expect(planner.filesToDelete(existing: Self.existing(), newFile: Self.newFile, retention: .keepAll).isEmpty)
    }

    @Test(arguments: [0, -3, 1])
    func keepLastBelowOneKeepsOnlyTheNewFile(count: Int) {
        let deleted = planner.filesToDelete(
            existing: Self.existing(), newFile: Self.newFile, retention: .keepLast(count))
        #expect(deleted.count == 5)
    }

    @Test func keepLastLargerThanExistingDeletesNothing() {
        #expect(
            planner.filesToDelete(existing: Self.existing(), newFile: Self.newFile, retention: .keepLast(50)).isEmpty)
    }

    @Test func neverDeletesForeignPartialOrOtherKinds() {
        let deleted = planner.filesToDelete(
            existing: Self.existing(), newFile: Self.newFile, retention: .keepOnlyLatest)
        let names = Set(deleted.map(\.name))
        #expect(!names.contains("Holiday.dmg"))
        #expect(!names.contains("Keys_2026-10-01_20-00.dmg"))
        #expect(!names.contains("Keys_2026-11-29_20-00.dmg.partial"))
        #expect(!names.contains("Keys.sparsebundle"))
        #expect(!names.contains(Self.newFile))
    }

    @Test func filesWithoutDateCountAsOldest() {
        let files = [Self.file("b.dmg", day: nil), Self.file("a.dmg", day: 3), Self.file("c.dmg", day: 2)]
        let deleted = planner.filesToDelete(existing: files, newFile: "new.dmg", retention: .keepLast(2))
        #expect(deleted.map(\.name) == ["b.dmg", "c.dmg"])
    }

    @Test func sameDateFallsBackToNameOrder() {
        let files = [Self.file("x_01.dmg", day: 1), Self.file("x_03.dmg", day: 1), Self.file("x_02.dmg", day: 1)]
        let deleted = planner.filesToDelete(existing: files, newFile: "x_04.dmg", retention: .keepLast(2))
        #expect(deleted.map(\.name) == ["x_01.dmg", "x_02.dmg"])
    }

    /// End to end with the fake destination: only files with the marker attribute are candidates.
    @Test func worksWithMarkerFromFakeDestination() async throws {
        let fileSystem = InMemoryFileSystem()
        let resolver = FakeDestinationResolver(fileSystem: fileSystem)
        let destination = Destination(kind: .localFolder(SourceRef(path: "~/Backups")), retention: .keepLast(2))
        let session = try await resolver.prepare(destination)
        let marker = FakeDestinationSession.markerAttribute
        for (index, name) in ["Keys_1.dmg", "Keys_2.dmg", "Keys_3.dmg", "Other.dmg"].enumerated() {
            let url = session.folder.appending(path: name)
            await fileSystem.addFile(
                url.path(percentEncoded: false), created: Date(timeIntervalSince1970: TimeInterval(index) * 60))
            if name != "Other.dmg" {
                try await fileSystem.setExtendedAttribute(marker, value: Data([1]), at: url)
            }
        }
        let existing = try await session.existingFiles()
        let deleted = planner.filesToDelete(existing: existing, newFile: "Keys_3.dmg", retention: destination.retention)
        await session.release()
        #expect(deleted.map(\.name) == ["Keys_1.dmg"])
        #expect(await resolver.releasedCount == 1)
    }
}
