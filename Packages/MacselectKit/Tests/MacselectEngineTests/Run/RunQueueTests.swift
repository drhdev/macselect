import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Synchronization
import Testing

@testable import MacselectEngine

@Suite("Run queue, activity and crash cleanup")
struct RunQueueTests {
    /// Collects the activities begun and ended.
    final class RecordingActivity: RunActivityAsserting {
        struct Token: RunActivityToken {
            let log: ActivityLog

            func end() async { log.append("end") }
        }

        let log = ActivityLog()

        func beginActivity(reason: String, userInitiated: Bool) async -> any RunActivityToken {
            log.append("begin \(userInitiated)")
            return Token(log: log)
        }
    }

    @Test("A second run waits behind the active one, a third is rejected")
    func queueing() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        let executor = harness.executor(resolved: resolved)
        await harness.files.holdCopies()

        let first = executor.run(RunHarness.request(collection))
        await harness.files.waitForCopies()
        let second = executor.run(RunHarness.request(collection))
        for _ in 0..<1000 where await executor.waitingCount(collection.id) < 1 {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(await executor.waitingCount(collection.id) == 1)
        let third = await collect(executor.run(RunHarness.request(collection)))
        #expect(third.outcome == .failed(.alreadyRunning(collectionName: "Notes")))
        #expect(await executor.isRunning(collection.id))

        await harness.files.releaseCopies()
        #expect(await collect(first).outcome == .succeeded)
        #expect(await collect(second).outcome == .succeeded)
        #expect(await harness.fileSystem.itemExists(at: URL(filePath: "/Backups/Local/Notes_2.dmg")))
        for _ in 0..<1000 where await executor.isRunning(collection.id) {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(await !executor.isRunning(collection.id))
        #expect(await harness.isClean())
    }

    @Test("Cancelling drops the waiting run as cancelled")
    func cancelWaiting() async throws {
        let harness = RunHarness()
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])
        let executor = harness.executor(resolved: resolved)
        await harness.files.holdCopies()

        let first = executor.run(RunHarness.request(collection))
        await harness.files.waitForCopies()
        let second = executor.run(RunHarness.request(collection))
        for _ in 0..<1000 where await executor.waitingCount(collection.id) < 1 {
            try await Task.sleep(for: .milliseconds(5))
        }
        await executor.cancel(collection.id)

        #expect(await collect(second).outcome == .cancelled)
        #expect(await collect(first).outcome == .cancelled)
        #expect(await harness.isClean())
        #expect(await harness.records(collection).count == 1)
    }

    @Test("Different collections run independently")
    func separateQueues() async throws {
        let harness = RunHarness()
        let one = RunHarness.collection(name: "One", destinations: [await harness.destination("One")])
        let two = RunHarness.collection(name: "Two", destinations: [await harness.destination("Two")])
        let executor = harness.executor(resolved: await harness.resolution(for: one, files: ["a.txt": "alpha"]))

        async let first = collect(executor.run(RunHarness.request(one)))
        async let second = collect(executor.run(RunHarness.request(two)))

        #expect(await first.outcome == .succeeded)
        #expect(await second.outcome == .succeeded)
    }

    @Test("A run holds a system activity and ends it")
    func activity() async throws {
        let harness = RunHarness()
        let recorder = RecordingActivity()
        let collection = RunHarness.collection(destinations: [await harness.destination("Local")])
        let resolved = await harness.resolution(for: collection, files: ["a.txt": "alpha"])

        let scheduled = RunRequest(collection: collection, trigger: .schedule)
        _ = await collect(harness.executor(resolved: resolved, activity: recorder).run(scheduled))

        #expect(recorder.log.snapshot == ["begin false", "end"])
    }

    @Test("Images left from a crash are detached and the temporary folder emptied")
    func orphanedImages() async throws {
        let harness = RunHarness()
        let images = harness.images
        let password = RunHarness.password
        let orphan = URL(filePath: "/Temp/Images/old-run/old.sparseimage")
        let other = URL(filePath: "/Users/test/Other.sparseimage")
        for url in [orphan, other] {
            _ = try await images.create(
                CreateImageRequest(url: url, volumeName: "x", sizeBytes: 1, format: .sparseImage, lowPriority: true),
                password: password)
            _ = try await images.attach(url, password: password)
        }

        await harness.executor().removeOrphanedTemporaryImages()

        #expect(try await images.attachedImages().map(\.imageURL) == [other])
        #expect(await harness.fileSystem.allPaths(below: "/Temp/Images").isEmpty)
        #expect(await harness.fileSystem.itemExists(at: other))
    }

    private func collect(_ stream: AsyncStream<RunProgress>) async -> [RunProgress] {
        var snapshots: [RunProgress] = []
        for await snapshot in stream { snapshots.append(snapshot) }
        return snapshots
    }
}

/// A thread-safe list of log lines.
final class ActivityLog: Sendable {
    private let storage = Mutex<[String]>([])

    func append(_ entry: String) { storage.withLock { $0.append(entry) } }

    var snapshot: [String] { storage.withLock { $0 } }
}
