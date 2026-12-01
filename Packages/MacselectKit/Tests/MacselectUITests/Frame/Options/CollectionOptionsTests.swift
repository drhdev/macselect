import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

/// Rejects templates with a `{` but no `}`, like the real renderer's "unbalanced brace" check.
private struct BraceCheckingRenderer: FileNameRendering {
    func render(_ template: String, context: FileNameContext) -> String {
        template.replacing("{collection}", with: context.collectionName).replacing(
            "{counter}", with: "\(context.counter)")
    }

    func validate(_ template: String) -> MacselectError? {
        template.contains("{") && !template.contains("}") ? .invalidFileNameTemplate(reason: "Missing brace.") : nil
    }
}

@Suite("Collection options")
struct CollectionOptionsTests {
    // MARK: Placeholders

    @Test func insertingKeepsTheImageExtensionLast() {
        #expect(CollectionOptions.inserting("{host}", into: "{collection}.dmg") == "{collection}{host}.dmg")
        #expect(CollectionOptions.inserting("{counter}", into: "Backup.DMG") == "Backup{counter}.DMG")
    }

    @Test func insertingAppendsWithoutExtension() {
        #expect(CollectionOptions.inserting("{host}", into: "Backup") == "Backup{host}")
        #expect(CollectionOptions.inserting("{collection}", into: "") == "{collection}")
    }

    @Test func placeholdersAreUniqueAndKnownToTheRenderer() {
        let tokens = CollectionOptions.placeholders.map(\.token)
        #expect(Set(tokens).count == tokens.count)
        #expect(tokens.allSatisfy { $0.hasPrefix("{") && $0.hasSuffix("}") })
        #expect(tokens.contains("{collection}"))
    }

    // MARK: Example

    @Test func exampleRendersThroughThePort() {
        let example = CollectionOptions.example(
            for: "{collection}_{counter}.dmg", collectionName: "Keys", renderer: BraceCheckingRenderer(),
            date: Date(timeIntervalSince1970: 0), timeZone: .gmt, hostName: "Mac")
        #expect(example == .valid("Keys_1.dmg"))
    }

    @Test func exampleReportsInvalidTemplates() {
        let example = CollectionOptions.example(
            for: "{collection.dmg", collectionName: "Keys", renderer: BraceCheckingRenderer(),
            date: Date(timeIntervalSince1970: 0), timeZone: .gmt, hostName: "Mac")
        #expect(example == .invalid(.invalidFileNameTemplate(reason: "Missing brace.")))
    }

    // MARK: Full image interval

    @Test func fullImageWeeksTurnsOnWithDefault() {
        #expect(
            CollectionOptions.fullImageWeeks(enabled: true, current: nil) == CollectionOptions.defaultFullImageWeeks)
        #expect(CollectionOptions.fullImageWeeks(enabled: true, current: 0) == CollectionOptions.defaultFullImageWeeks)
        #expect(CollectionOptions.fullImageWeeks(enabled: true, current: 99) == CollectionOptions.defaultFullImageWeeks)
    }

    @Test func fullImageWeeksKeepsValidValueAndTurnsOff() {
        #expect(CollectionOptions.fullImageWeeks(enabled: true, current: 8) == 8)
        #expect(CollectionOptions.fullImageWeeks(enabled: false, current: 8) == nil)
    }

    @Test func writesFullImageOnlyForPositiveInterval() {
        #expect(!CollectionOptions.writesFullImage(Action(mode: .continuousSparsebundle)))
        #expect(!CollectionOptions.writesFullImage(Action(mode: .continuousSparsebundle, fullImageEveryWeeks: 0)))
        #expect(CollectionOptions.writesFullImage(Action(mode: .continuousSparsebundle, fullImageEveryWeeks: 2)))
    }

    // MARK: Drive subfolder

    @Test func subfolderIsNormalized() {
        #expect(CollectionOptions.normalizedSubfolder("macselect") == "macselect")
        #expect(CollectionOptions.normalizedSubfolder("  /Backups//Mac/ ") == "Backups/Mac")
        #expect(CollectionOptions.normalizedSubfolder(" Backups / Mac ") == "Backups/Mac")
    }

    @Test func emptySubfolderMeansTopLevel() {
        #expect(CollectionOptions.normalizedSubfolder("") == "")
        #expect(CollectionOptions.normalizedSubfolder(" / ") == "")
    }

    @Test func subfolderLeavingTheDriveIsRefused() {
        #expect(CollectionOptions.normalizedSubfolder("..") == nil)
        #expect(CollectionOptions.normalizedSubfolder("Backups/../../etc") == nil)
        #expect(CollectionOptions.normalizedSubfolder("./Backups") == nil)
        #expect(CollectionOptions.normalizedSubfolder("Backups..old") == "Backups..old")
    }

    @Test func settingSubfolderKeepsDriveAndEjectOption() {
        let drive = Destination(
            kind: .removableVolume(volumeUUID: "A1B2", subfolder: "macselect", ejectAfterRun: true),
            retention: .keepLast(2))
        let changed = CollectionOptions.settingSubfolder("Backups/Mac", of: drive)
        #expect(changed.id == drive.id)
        #expect(changed.retention == .keepLast(2))
        #expect(changed.kind == .removableVolume(volumeUUID: "A1B2", subfolder: "Backups/Mac", ejectAfterRun: true))
    }

    @Test func settingSubfolderLeavesOtherKindsUnchanged() throws {
        let url = try #require(URL(string: "smb://nas.local/backup"))
        let share = Destination(kind: .networkShare(url: url, username: nil))
        #expect(CollectionOptions.settingSubfolder("x", of: share) == share)
    }
}
