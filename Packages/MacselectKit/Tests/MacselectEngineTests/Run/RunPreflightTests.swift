import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("Run pipeline: pre-check, passwords and destinations")
struct RunPreflightTests {
    @Test("Without a stored password the run fails before touching any destination")
    func missingPassword() async throws {
        let harness = RunHarness()
        try await harness.secrets.deleteSecret(for: .imagePassword(.default, version: 0))
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .failed(.passwordMissing))
        #expect(await harness.destinations.preparedCount == 0)
        #expect(await harness.images.log.isEmpty)
        #expect(await harness.records(collection).first?.outcome == .failed(.passwordMissing))
    }

    @Test("An own collection password is read in the version the collection records")
    func ownPasswordVersion() async throws {
        let harness = RunHarness()
        var collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        collection.action.password = .collection(collection.id, version: 3)
        try await harness.secrets.store(RunHarness.password, for: .collectionPassword(collection.id, version: 3))
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        let stamp = PasswordStamp(ref: .collection(collection.id, version: 3), version: 3)
        #expect(await harness.records(collection).first?.password == stamp)
    }

    @Test("Ask every run: the entered password is used, without it the run fails")
    func askEveryRun() async throws {
        let harness = RunHarness()
        try await harness.secrets.deleteSecret(for: .imagePassword(.default, version: 0))
        let action = Action(
            fileNameTemplate: "{collection}_{counter}.dmg", verification: .quick, askPasswordEachRun: true)
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")], action: action)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        let executor = harness.executor(resolved: resolved)

        let without = await RunHarness.run(executor, RunHarness.request(collection))
        let with = await RunHarness.run(executor, RunHarness.request(collection, password: SecretData("entered")))

        #expect(without.outcome == .failed(.passwordMissing))
        #expect(with.outcome == .succeeded)
    }

    @Test("The default password is read in the version from the settings")
    func passwordVersion() async throws {
        let harness = RunHarness()
        try await harness.settings.save(AppSettings(defaultPasswordVersion: 3))
        try await harness.secrets.store(SecretData("v3"), for: .imagePassword(.default, version: 3))
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        let manifest = try #require(await harness.files.manifest(at: "/Volumes/fake-1/_macselect/manifest.json"))
        #expect(manifest.password == PasswordStamp(ref: .default, version: 3))
    }

    @Test("A disconnected destination is reported, the others are still written")
    func oneDestinationMissing() async throws {
        let harness = RunHarness()
        let present = await harness.destination("Present")
        let missing = await harness.destination("Missing", availability: .notConnected)
        let collection = RunHarness.collection(destinations: [present, missing])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeededWithWarnings)
        let record = try #require(await harness.records(collection).first)
        let missingOutcome = record.destinations.first { $0.destinationID == missing.id }?.outcome
        #expect(missingOutcome == .failed(.volumeNotFound(name: "Missing")))
        #expect(await harness.fileSystem.itemExists(at: URL(filePath: "/Backups/Present/Notes_1.dmg")))
        #expect(await harness.isClean())
    }

    @Test("When no destination is reachable the run fails without building an image")
    func allDestinationsMissing() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("Missing", availability: .notConnected)])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .failed(.volumeNotFound(name: "Missing")))
        #expect(await harness.images.log.isEmpty)
        #expect(await harness.isClean())
    }

    @Test("Not enough space at every destination fails before creating an image")
    func insufficientSpace() async throws {
        let harness = RunHarness()
        let problem = MacselectError.insufficientSpace(volume: "Local", missingBytes: 10)
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(
            harness.executor(resolved: resolved, constraints: StubConstraintChecker(problems: [problem])),
            RunHarness.request(collection))

        #expect(snapshots.outcome == .failed(problem))
        #expect(await harness.images.log.isEmpty)
        #expect(await harness.isClean())
    }

    @Test("A file system limit names the image file, not the destination")
    func fileTooLargeNamesTheImage() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(destinations: [await harness.destination("Stick")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(
            harness.executor(resolved: resolved, constraints: FAT32Checker()), RunHarness.request(collection))

        #expect(snapshots.outcome == .failed(.fileTooLargeForFileSystem(fileName: "Notes_1.dmg", fileSystem: "FAT32")))
        #expect(await harness.isClean())
    }

    @Test("Resolver errors, missing destinations and invalid templates fail the run")
    func preflightErrors() async throws {
        let harness = RunHarness()
        let resolverError = MacselectError.sourceMissing(path: "/Users/test/Gone")
        let plain = RunHarness.collection(destinations: [await harness.destination("Local")])
        let failing = await RunHarness.run(
            harness.executor(resolverError: resolverError), RunHarness.request(plain))
        #expect(failing.outcome == .failed(resolverError))

        // Checked before the resolver and the password: the resolver error must not win.
        let empty = RunHarness.collection(destinations: [])
        let noDestinations = await RunHarness.run(
            harness.executor(resolverError: resolverError), RunHarness.request(empty))
        #expect(noDestinations.outcome == .failed(.noDestinations(collectionName: "Notes")))
        #expect(noDestinations.allSatisfy { $0.phase != .resolving })

        let broken = RunHarness.collection(
            destinations: [await harness.destination("Other")], action: Action(fileNameTemplate: "{bogus}.dmg"))
        let invalid = await RunHarness.run(harness.executor(), RunHarness.request(broken))
        guard case .failed(.invalidFileNameTemplate) = invalid.outcome else {
            Issue.record("Expected an invalid template, got \(String(describing: invalid.outcome))")
            return
        }
        #expect(await harness.isClean())
    }

    @Test("File names avoid existing images and a template without .dmg gets the extension")
    func fileNames() async throws {
        let harness = RunHarness()
        await harness.fileSystem.addFile("/Backups/Local/Notes_1.dmg", contents: Data("old".utf8))
        await harness.fileSystem.addFile("/Backups/Local/Notes_2.dmg.partial", contents: Data("old".utf8))
        let action = Action(fileNameTemplate: "{collection}_{counter}", verification: .quick)
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")], action: action)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        #expect(await harness.fileSystem.itemExists(at: URL(filePath: "/Backups/Local/Notes_3.dmg")))
    }

    @Test("A fixed template that already exists falls back to a unique name")
    func fixedNameCollision() async throws {
        let harness = RunHarness()
        await harness.fileSystem.addFile("/Backups/Local/Notes.dmg", contents: Data("old".utf8))
        let action = Action(fileNameTemplate: "{collection}.dmg", verification: .quick)
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")], action: action)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        let names = await harness.fileSystem.allPaths(below: "/Backups/Local")
        #expect(names.count == 2)
        #expect(names.contains { $0.hasPrefix("/Backups/Local/Notes-") && $0.hasSuffix(".dmg") })
        #expect(await harness.fileSystem.contents(of: "/Backups/Local/Notes.dmg") == Data("old".utf8))
    }
}

/// Treats every destination as a FAT32 stick that is too small for any image.
private struct FAT32Checker: TargetConstraintChecking {
    func estimatedImageBytes(for resolved: ResolvedCollection, action: Action) -> Int64 { 5_000_000_000 }

    func problems(imageBytes: Int64, volume: VolumeInfo, destinationName: String, fileName: String)
        -> [MacselectError]
    {
        [.fileTooLargeForFileSystem(fileName: fileName, fileSystem: "FAT32")]
    }
}
