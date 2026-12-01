import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("Run pipeline: content, root entries and retention")
struct RunContentTests {
    static let manifestPath = "/Volumes/fake-1/_macselect/manifest.json"

    @Test("A source that disappeared after resolving is skipped with a warning")
    func missingSource() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha", "gone.txt": "gone"])
        try await harness.fileSystem.removeItem(at: URL(filePath: "/Users/test/Sources/gone.txt"))

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeededWithWarnings)
        let manifest = try #require(await harness.files.manifest(at: Self.manifestPath))
        #expect(manifest.entries.map(\.targetPath) == ["a.txt"])
        let record = try #require(await harness.records(collection).first)
        #expect(record.issues.map(\.status) == [.missing])
        #expect(record.issues.first?.path == "~/Sources/gone.txt")
        #expect(await harness.isClean())
    }

    @Test("Root entries go through the helper when it is installed and allows them")
    func rootEntriesWithHelper() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(
            for: collection, files: ["a.txt": "alpha", "root.conf": "secret"], status: ["root.conf": .needsRoot])
        try await harness.helper.updateAllowlist([URL(filePath: "/Users/test/Sources/root.conf")])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        let manifest = try #require(await harness.files.manifest(at: Self.manifestPath))
        #expect(manifest.entries.map(\.targetPath) == ["a.txt", "root.conf"])
    }

    @Test(
        "Root entries are skipped with a warning without a usable helper",
        arguments: ["missing", "notInstalled", "rejected"])
    func rootEntriesWithoutHelper(situation: String) async throws {
        let harness = RunHarness(helperStatus: situation == "notInstalled" ? .notInstalled : .installed(version: "1"))
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(
            for: collection, files: ["a.txt": "alpha", "root.conf": "secret"], status: ["root.conf": .needsRoot])

        let snapshots = await RunHarness.run(
            harness.executor(resolved: resolved, withHelper: situation != "missing"), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeededWithWarnings)
        let manifest = try #require(await harness.files.manifest(at: Self.manifestPath))
        #expect(manifest.entries.map(\.targetPath) == ["a.txt"])
        #expect(await harness.records(collection).first?.issues.map(\.status) == [.needsRoot])
        #expect(await harness.isClean())
    }

    @Test("A moved entry is backed up like an OK one and the run still succeeds")
    func movedEntryIsBackedUp() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        var resolved = await harness.resolution(
            for: collection, files: ["a.txt": "alpha", "moved.txt": "beta"], status: ["moved.txt": .moved])
        resolved.issues = [NodeIssue(nodeID: NodeID(), status: .moved, path: "~/Sources/moved.txt")]

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        let manifest = try #require(await harness.files.manifest(at: Self.manifestPath))
        #expect(manifest.entries.map(\.targetPath) == ["a.txt", "moved.txt"])
    }

    @Test("Empty virtual folders of the tree are created in the image")
    func emptyVirtualFolder() async throws {
        let harness = RunHarness()
        let tree: [TreeNode] = [.folder(FolderNode(name: "Empty", children: [.folder(FolderNode(name: "Inner"))]))]
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")], tree: tree)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        let created = await harness.files.createdDirectories
        #expect(created.contains("/Volumes/fake-1/Empty/"))
        #expect(created.contains("/Volumes/fake-1/Empty/Inner/"))
    }

    @Test("Retention deletes only marked images of this collection")
    func retentionDeletesOnlyOwnImages() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("Local", retention: .keepOnlyLatest)])
        let marker = Data(collection.id.description.utf8)
        let fileSystem = harness.fileSystem
        for name in ["Notes_7.dmg", "Other_1.dmg", "Notes_8.dmg"] {
            await fileSystem.addFile("/Backups/Local/\(name)", contents: Data("old".utf8))
        }
        for name in ["Notes_7.dmg", "Other_1.dmg"] {
            try await fileSystem.setExtendedAttribute(
                ImageMarker.attributeName, value: marker, at: URL(filePath: "/Backups/Local/\(name)"))
        }
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        let remaining = await fileSystem.allPaths(below: "/Backups/Local")
        #expect(
            remaining == ["/Backups/Local/Notes_1.dmg", "/Backups/Local/Notes_8.dmg", "/Backups/Local/Other_1.dmg"])
    }

    @Test("Retention asks the injected file name port whether a marked image belongs to the collection")
    func retentionUsesFileNamePort() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("Local", retention: .keepOnlyLatest)])
        await harness.fileSystem.addFile("/Backups/Local/Notes_7.dmg", contents: Data("old".utf8))
        try await harness.fileSystem.setExtendedAttribute(
            ImageMarker.attributeName, value: Data(collection.id.description.utf8),
            at: URL(filePath: "/Backups/Local/Notes_7.dmg"))
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        // The renderer renders like the real one but recognizes no name, so nothing may be deleted.
        let snapshots = await RunHarness.run(
            harness.executor(resolved: resolved, fileNames: NeverMatchingRenderer()), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        let remaining = await harness.fileSystem.allPaths(below: "/Backups/Local")
        #expect(remaining == ["/Backups/Local/Notes_1.dmg", "/Backups/Local/Notes_7.dmg"])
    }

    @Test("Progress phases arrive in order and end with the outcome")
    func progressPhases() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("First"), await harness.destination("Second")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        var phases: [RunPhase] = []
        for snapshot in snapshots where phases.last != snapshot.phase { phases.append(snapshot.phase) }
        let expected: [RunPhase] = [
            .resolving, .preflight, .creatingImage, .mounting, .copying, .writingManifest, .unmounting, .converting,
            .verifying, .transferring, .applyingRetention, .transferring, .applyingRetention, .cleaningUp, .finished,
        ]
        #expect(phases == expected)
        #expect(snapshots.dropLast().allSatisfy { $0.outcome == nil })
        #expect(snapshots.allSatisfy { $0.collectionID == collection.id })
    }
}

/// Renders like `FileNameRenderer` but relies on the port's default `matches`, which recognizes nothing.
private struct NeverMatchingRenderer: FileNameRendering {
    let base = FileNameRenderer()

    func render(_ template: String, context: FileNameContext) -> String { base.render(template, context: context) }
    func validate(_ template: String) -> MacselectError? { base.validate(template) }
}
