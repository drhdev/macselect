import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("Run pipeline: continuous archive")
struct RunContinuousTests {
    static let continuous = Action(
        mode: .continuousSparsebundle, fileNameTemplate: "{collection}_{counter}.dmg", verification: .quick)
    static let bundle = URL(filePath: "/Backups/Archive/Notes.sparsebundle", directoryHint: .isDirectory)

    @Test("The first run creates the archive at the destination and marks it")
    func createsBundle() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("Archive")], action: Self.continuous)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        #expect(snapshots.contains { $0.phase == .synchronizing })
        #expect(await harness.fileSystem.itemExists(at: Self.bundle))
        let marker = try await harness.fileSystem.extendedAttribute(ImageMarker.attributeName, at: Self.bundle)
        #expect(marker == Data(collection.id.description.utf8))
        #expect(
            await harness.records(collection).first?.destinations.first?.outcome
                == .written(fileName: "Notes.sparsebundle", bytes: 5))
        #expect(await !harness.images.log.contains(.convert))
        #expect(await harness.isClean())
    }

    @Test("Later runs copy only changes, remove stale files and compact the archive")
    func synchronizesDifferences() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("Archive")], action: Self.continuous)
        let firstResolution = await harness.resolution(for: collection, files: ["a.txt": "alpha", "old.txt": "old"])
        _ = await RunHarness.run(harness.executor(resolved: firstResolution), RunHarness.request(collection))

        // The fake forgets the mounted content on detach; restore it where the second attach mounts.
        let manifestData = try #require(await harness.files.writtenFiles["/Volumes/fake-1/_macselect/manifest.json"])
        await harness.fileSystem.addFile("/Volumes/fake-2/_macselect/manifest.json", contents: manifestData)
        await harness.fileSystem.addFile("/Volumes/fake-2/a.txt", contents: Data("alpha".utf8))
        await harness.fileSystem.addFile("/Volumes/fake-2/old.txt", contents: Data("old".utf8))
        let copiesBefore = await harness.files.copiedTargets.count
        let secondResolution = await harness.resolution(for: collection, files: ["a.txt": "alpha", "new.txt": "new"])

        let snapshots = await RunHarness.run(
            harness.executor(resolved: secondResolution), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        #expect(await Array(harness.files.copiedTargets.dropFirst(copiesBefore)) == ["/Volumes/fake-2/new.txt"])
        #expect(await harness.files.removedPaths.contains("/Volumes/fake-2/old.txt"))
        #expect(await harness.images.log.contains(.compact))
        let manifest = try #require(await harness.files.manifest(at: "/Volumes/fake-2/_macselect/manifest.json"))
        #expect(manifest.entries.map(\.targetPath) == ["a.txt", "new.txt"])
        #expect(await harness.isClean())
    }

    @Test("A changed default password is applied to the archive with chpass")
    func passwordChange() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("Archive")], action: Self.continuous)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        let executor = harness.executor(resolved: resolved)
        _ = await RunHarness.run(executor, RunHarness.request(collection))
        harness.clock.advance(by: 3_600)
        try await harness.settings.save(AppSettings(defaultPasswordVersion: 1))
        try await harness.secrets.store(SecretData("new password"), for: .imagePassword(.default, version: 1))

        let snapshots = await RunHarness.run(executor, RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        #expect(await harness.images.log.contains(.changePassword))
        #expect(await harness.records(collection).first?.password == PasswordStamp(ref: .default, version: 1))
    }

    @Test("A failure while creating the archive removes the new bundle")
    func failureRemovesNewBundle() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("Archive")], action: Self.continuous)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        let error = MacselectError.diskImageFailed(operation: "attach", detail: "injected")
        await harness.images.fail(.attach, with: error)

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .failed(error))
        #expect(await !harness.fileSystem.itemExists(at: Self.bundle))
        #expect(await harness.isClean())
    }

    @Test("Not enough space for a new archive fails that destination")
    func noSpaceForBundle() async throws {
        let harness = RunHarness()
        let destination = await harness.destination("Archive")
        await harness.destinations.configure(
            destination.id, folder: URL(filePath: "/Backups/Archive", directoryHint: .isDirectory), availableBytes: 2)
        let collection = RunHarness.collection(destinations: [destination], action: Self.continuous)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .failed(.insufficientSpace(volume: "Archive", missingBytes: 3)))
        #expect(await harness.images.log.isEmpty)
        #expect(await harness.isClean())
    }

    @Test("A full DMG is written when none is recent enough, and not again the next time")
    func periodicFullImage() async throws {
        let harness = RunHarness()
        var action = Self.continuous
        action.fullImageEveryWeeks = 4
        let collection = RunHarness.collection(destinations: [await harness.destination("Archive")], action: action)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        let executor = harness.executor(resolved: resolved)

        let first = await RunHarness.run(executor, RunHarness.request(collection))
        let second = await RunHarness.run(executor, RunHarness.request(collection))

        #expect(first.outcome == .succeeded)
        #expect(second.outcome == .succeeded)
        let paths = await harness.fileSystem.allPaths(below: "/Backups/Archive")
        #expect(paths.filter { $0.hasSuffix(".dmg") } == ["/Backups/Archive/Notes_1.dmg"])
        #expect(await harness.isClean())
    }
}
