import Foundation
import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectEngine

@Suite("TargetConstraintChecker")
struct TargetConstraintCheckerTests {
    let checker = TargetConstraintChecker()
    static let gigabyte: Int64 = 1_000_000_000

    static func volume(_ fileSystem: FileSystemKind, available: Int64) -> VolumeInfo {
        VolumeInfo(
            name: "KEY-01", uuid: "UUID", mountPoint: URL(filePath: "/Volumes/KEY-01"), fileSystem: fileSystem,
            availableBytes: available, totalBytes: 64 * gigabyte, isInternal: false, isRemovable: true,
            isNetwork: false)
    }

    static func entry(_ path: String, size: Int64, isDirectory: Bool = false, status: EntryStatus = .ok)
        -> ResolvedEntry
    {
        ResolvedEntry(
            nodeID: NodeID(), sourceURL: URL(filePath: "/src/\(path)"), targetPath: path, isDirectory: isDirectory,
            size: size, modificationDate: nil, status: status)
    }

    static func resolved(_ entries: [ResolvedEntry]) -> ResolvedCollection {
        ResolvedCollection(collectionID: CollectionID(), resolvedAt: Date(timeIntervalSince1970: 0), entries: entries)
    }

    // MARK: - Estimate

    @Test func emptyCollectionNeedsOnlyOverhead() {
        #expect(checker.estimatedImageBytes(for: Self.resolved([]), action: Action()) == 32 * 1024 * 1024)
    }

    @Test func estimateRoundsToBlocksAndAddsReserve() {
        let entries = [
            Self.entry("a", size: 1), Self.entry("b", size: 4096), Self.entry("dir", size: 999, isDirectory: true),
            Self.entry("missing", size: 1_000_000, status: .missing),
        ]
        // a: 4096 + 1024, b: 4096 + 1024, dir: 0 + 1024; missing is not included.
        let content: Int64 = 4096 + 1024 + 4096 + 1024 + 1024
        let expected = content + content / 100 * 10 + 32 * 1024 * 1024
        #expect(checker.estimatedImageBytes(for: Self.resolved(entries), action: Action()) == expected)
    }

    @Test func estimateIsAtLeastContentSize() {
        let entries = (0..<100).map { Self.entry("f\($0)", size: 123_456_789) }
        let resolved = Self.resolved(entries)
        #expect(checker.estimatedImageBytes(for: resolved, action: Action()) > resolved.totalBytes)
    }

    @Test func estimateSaturatesInsteadOfOverflowing() {
        let entries = [Self.entry("huge", size: .max), Self.entry("huge2", size: .max)]
        #expect(checker.estimatedImageBytes(for: Self.resolved(entries), action: Action()) == .max)
    }

    // MARK: - Problems

    @Test func fitsOnLargeExFATDrive() {
        #expect(
            checker.problems(
                imageBytes: 8 * Self.gigabyte, volume: Self.volume(.exfat, available: 20 * Self.gigabyte),
                destinationName: "KEY-01", fileName: "Notes.dmg"
            ).isEmpty)
    }

    @Test func fat32RejectsImagesAboveFourGigabytes() {
        let problems = checker.problems(
            imageBytes: 5 * Self.gigabyte, volume: Self.volume(.fat32, available: 50 * Self.gigabyte),
            destinationName: "KEY-01", fileName: "Notes.dmg")
        #expect(problems == [.fileTooLargeForFileSystem(fileName: "Notes.dmg", fileSystem: "FAT32")])
    }

    @Test func fat32AcceptsImagesBelowLimit() {
        #expect(
            checker.problems(
                imageBytes: 4_000_000_000, volume: Self.volume(.fat32, available: 50 * Self.gigabyte),
                destinationName: "KEY-01", fileName: "Notes.dmg"
            ).isEmpty)
    }

    @Test func reportsMissingSpaceIncludingReserve() {
        let image = 20 * Self.gigabyte
        let problems = checker.problems(
            imageBytes: image, volume: Self.volume(.apfs, available: 9 * Self.gigabyte), destinationName: "NAS",
            fileName: "Notes.dmg")
        let reserve = image / 100 * 5
        #expect(problems == [.insufficientSpace(volume: "NAS", missingBytes: image + reserve - 9 * Self.gigabyte)])
    }

    @Test func smallImagesNeedTheMinimumReserve() {
        let available: Int64 = 150_000_000
        #expect(checker.requiredReserve(forImageBytes: 1_000_000) == 100_000_000)
        let problems = checker.problems(
            imageBytes: 60_000_000, volume: Self.volume(.apfs, available: available), destinationName: "Disk",
            fileName: "Notes.dmg")
        #expect(problems == [.insufficientSpace(volume: "Disk", missingBytes: 10_000_000)])
    }

    @Test func bothProblemsAtOnce() {
        let problems = checker.problems(
            imageBytes: 5 * Self.gigabyte, volume: Self.volume(.fat32, available: Self.gigabyte), destinationName: "K",
            fileName: "Notes.dmg")
        #expect(problems.count == 2)
    }

    @Test func negativeSizesCountAsZero() {
        #expect(
            checker.problems(
                imageBytes: -5, volume: Self.volume(.fat32, available: Self.gigabyte), destinationName: "K",
                fileName: "Notes.dmg"
            ).isEmpty)
    }
}
