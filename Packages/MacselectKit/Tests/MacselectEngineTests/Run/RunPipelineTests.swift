import CryptoKit
import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("Run pipeline: new image per run")
struct RunPipelineTests {
    static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    @Test("Two destinations get the verified image, marked, and nothing is left behind")
    func twoDestinations() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("First"), await harness.destination("Second")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha", "docs/b.txt": "beta"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        #expect(snapshots.last?.phase == .finished)
        #expect(snapshots.contains { $0.phase == .transferring })
        for folder in ["/Backups/First", "/Backups/Second"] {
            let image = URL(filePath: "\(folder)/Notes_1.dmg")
            #expect(await harness.fileSystem.contents(of: image.path()) == Data("final".utf8))
            let marker = try await harness.fileSystem.extendedAttribute(ImageMarker.attributeName, at: image)
            #expect(marker == Data(collection.id.description.utf8))
        }
        #expect(await harness.isClean())

        let manifest = try #require(await harness.files.manifest(at: "/Volumes/fake-1/_macselect/manifest.json"))
        #expect(manifest.entries.map(\.targetPath) == ["a.txt", "docs/b.txt"])
        #expect(manifest.entries.first?.sha256 == Self.sha256("alpha"))
        #expect(manifest.hostName == RunHarness.hostName)
        #expect(await harness.files.writtenFiles["/Volumes/fake-1/_macselect/README.txt"] != nil)

        let record = try #require(await harness.records(collection).first)
        #expect(record.outcome == .succeeded)
        #expect(record.fileCount == 2)
        #expect(record.totalBytes == 9)
        #expect(
            record.destinations.map(\.outcome)
                == Array(repeating: .written(fileName: "Notes_1.dmg", bytes: 5), count: 2))
        #expect(record.password == PasswordStamp(ref: .default, version: 0))
    }

    @Test("A single fast local destination builds in place without the temporary folder")
    func directBuild() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        #expect(await harness.fileSystem.itemExists(at: URL(filePath: "/Backups/Local/Notes_1.dmg")))
        #expect(await harness.files.createdDirectories.allSatisfy { !$0.hasPrefix("/Temp") })
        #expect(await harness.files.copiedTargets.allSatisfy { $0.hasPrefix("/Volumes/") })
        #expect(await harness.isClean())
    }

    @Test("A single network destination is built in the temporary folder and transferred")
    func networkDestination() async throws {
        let harness = RunHarness()
        let destination = await harness.destination("NAS", availability: .available(RunHarness.networkVolume))
        let collection = RunHarness.collection(destinations: [destination])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        #expect(await harness.files.copiedTargets.contains("/Backups/NAS/Notes_1.dmg.partial"))
        #expect(await harness.fileSystem.itemExists(at: URL(filePath: "/Backups/NAS/Notes_1.dmg")))
        #expect(await harness.isClean())
    }

    @Test(
        "A failing image step leaves nothing behind",
        arguments: [FakeDiskImageService.Operation.create, .attach, .detach, .convert, .verify], [1, 2])
    func failingStep(operation: FakeDiskImageService.Operation, destinationCount: Int) async throws {
        let harness = RunHarness()
        var destinations: [Destination] = []
        for index in 0..<destinationCount { destinations.append(await harness.destination("D\(index)")) }
        let collection = RunHarness.collection(destinations: destinations)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        let error = MacselectError.diskImageFailed(operation: operation.rawValue, detail: "injected")
        await harness.images.fail(operation, with: error)

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .failed(error))
        #expect(await harness.isClean())
        let remaining = await harness.fileSystem.allPaths(below: "/Backups")
        #expect(remaining.allSatisfy { !$0.hasSuffix(".dmg") })
        #expect(await harness.records(collection).first?.outcome == .failed(error))
    }

    @Test("Cancelling during the copy ends as cancelled and leaves nothing behind")
    func cancelDuringCopy() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(
            destinations: [await harness.destination("First"), await harness.destination("Second")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        let executor = harness.executor(resolved: resolved)
        await harness.files.holdCopies()

        let stream = executor.run(RunHarness.request(collection))
        await harness.files.waitForCopies()
        #expect(await executor.isRunning(collection.id))
        await executor.cancel(collection.id)
        var last: RunProgress?
        for await snapshot in stream { last = snapshot }

        #expect(last?.outcome == .cancelled)
        #expect(await harness.isClean())
        #expect(await harness.fileSystem.allPaths(below: "/Backups") == ["/Backups/First", "/Backups/Second"])
        #expect(await harness.records(collection).first?.outcome == .cancelled)
    }

    @Test("A checksum mismatch at one destination fails only that destination")
    func checksumMismatch() async throws {
        let harness = RunHarness()
        let first = await harness.destination("First")
        let second = await harness.destination("Second")
        let collection = RunHarness.collection(destinations: [first, second])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        await harness.files.corruptChecksums(ofPathsContaining: "/Backups/Second/")

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeededWithWarnings)
        let record = try #require(await harness.records(collection).first)
        #expect(
            record.destinations.first { $0.destinationID == first.id }?.outcome
                == .written(fileName: "Notes_1.dmg", bytes: 5))
        #expect(
            record.destinations.first { $0.destinationID == second.id }?.outcome
                == .failed(.checksumMismatch(fileName: "Notes_1.dmg")))
        #expect(await harness.fileSystem.allPaths(below: "/Backups/Second").isEmpty)
        #expect(await harness.isClean())
    }

    @Test("Full verification compares every checksum of the manifest")
    func fullVerification() async throws {
        for matches in [true, false] {
            let harness = RunHarness()
            let action = Action(fileNameTemplate: "{collection}_{counter}.dmg", verification: .full)
            let collection = RunHarness.collection(destinations: [await harness.destination("Local")], action: action)
            let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
            // The fake mounts every attach at a fresh point; the verification attach is the second one.
            await harness.fileSystem.addFile(
                "/Volumes/fake-2/a.txt", contents: Data((matches ? "alpha" : "other").utf8))

            let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

            #expect(snapshots.outcome == (matches ? .succeeded : .failed(.checksumMismatch(fileName: "a.txt"))))
            #expect(await harness.isClean())
            #expect(await harness.fileSystem.itemExists(at: URL(filePath: "/Backups/Local/Notes_1.dmg")) == matches)
        }
    }

    @Test("Verification off skips hdiutil verify")
    func verificationOff() async throws {
        let harness = RunHarness()
        let action = Action(fileNameTemplate: "{collection}_{counter}.dmg", verification: .off)
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")], action: action)
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let snapshots = await RunHarness.run(harness.executor(resolved: resolved), RunHarness.request(collection))

        #expect(snapshots.outcome == .succeeded)
        #expect(await !harness.images.log.contains(.verify))
    }
}
