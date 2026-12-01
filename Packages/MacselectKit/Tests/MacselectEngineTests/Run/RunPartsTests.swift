import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Synchronization
import Testing

@testable import MacselectEngine

@Suite("Run building blocks")
struct RunPartsTests {
    /// A clock for the reporter that tests move by hand.
    final class TestElapsed: Sendable {
        private let value = Mutex<Duration>(.zero)

        func advance(by duration: Duration) { value.withLock { $0 += duration } }

        var now: Duration { value.withLock { $0 } }
    }

    static func entry(_ name: String, size: Int64) -> ResolvedEntry {
        ResolvedEntry(
            nodeID: NodeID(), sourceURL: URL(filePath: "/Users/test/\(name)"), targetPath: name, isDirectory: false,
            size: size, modificationDate: nil, status: .ok)
    }

    // MARK: Compression

    @Test("Mostly compressed content is not compressed again")
    func compression() {
        let photos = [Self.entry("a.jpg", size: 900), Self.entry("b.txt", size: 100)]
        let texts = [Self.entry("a.jpg", size: 100), Self.entry("b.txt", size: 900)]
        #expect(CompressionPolicy.format(for: .automatic, entries: photos) == .readOnly)
        #expect(CompressionPolicy.format(for: .automatic, entries: texts) == .compressed)
        #expect(CompressionPolicy.format(for: .automatic, entries: []) == .compressed)
        #expect(CompressionPolicy.format(for: .on, entries: photos) == .compressed)
        #expect(CompressionPolicy.format(for: .off, entries: texts) == .readOnly)
    }

    // MARK: Progress

    @Test("Byte updates are throttled to ten per second, phase changes are sent at once")
    func throttle() async {
        let (stream, continuation) = AsyncStream.makeStream(of: RunProgress.self)
        let elapsed = TestElapsed()
        let reporter = ProgressReporter(
            runID: RunID(), collectionID: CollectionID(), continuation: continuation, elapsed: { elapsed.now })

        reporter.begin(.copying, totalBytes: 1_000)
        for step in 1...50 {
            elapsed.advance(by: .milliseconds(10))
            reporter.advance(completedBytes: Int64(step * 10))
        }
        reporter.begin(.converting)
        reporter.finish(.succeeded)
        reporter.finish(.cancelled)
        reporter.advance(completedBytes: 1)

        var snapshots: [RunProgress] = []
        for await snapshot in stream { snapshots.append(snapshot) }
        let copying = snapshots.filter { $0.phase == .copying }
        // One for the phase start plus one per 100 ms over 500 ms.
        #expect(copying.count == 6)
        #expect(copying.last?.completedBytes == 500)
        #expect(snapshots.map(\.phase).suffix(2) == [.converting, .finished])
        #expect(snapshots.last?.outcome == .succeeded)
        #expect(reporter.current.outcome == .succeeded)
    }

    @Test("The remaining time is estimated after the warm-up from the phase throughput")
    func estimate() {
        #expect(ProgressReporter.estimate(completed: 100, total: 1_000, elapsed: .milliseconds(500)) == nil)
        #expect(ProgressReporter.estimate(completed: 0, total: 1_000, elapsed: .seconds(5)) == nil)
        #expect(ProgressReporter.estimate(completed: 1_000, total: 1_000, elapsed: .seconds(5)) == nil)
        #expect(ProgressReporter.estimate(completed: 250, total: 1_000, elapsed: .seconds(2)) == .seconds(6))
    }

    // MARK: Cleanup

    @Test("The cleanup chain runs in reverse order and forces detach after a failure")
    func cleanupChain() async throws {
        let fileSystem = InMemoryFileSystem()
        let images = FakeDiskImageService(fileSystem: fileSystem)
        let image = URL(filePath: "/Temp/Images/run/x.sparseimage")
        _ = try await images.create(
            CreateImageRequest(url: image, volumeName: "x", sizeBytes: 1, format: .sparseImage, lowPriority: true),
            password: RunHarness.password)
        let mounted = try await images.attach(image, password: RunHarness.password)
        let cleanup = RunCleanup(images: images, fileWriter: fileSystem)
        await cleanup.push(.removeItem(URL(filePath: "/Temp/Images/run", directoryHint: .isDirectory)))
        await cleanup.push(.detach(mounted))
        let kept = await cleanup.push(.removeItem(URL(filePath: "/Keep")))
        await fileSystem.addFile("/Keep", contents: Data())
        await cleanup.discard(kept)
        // The first detach fails; the chain retries it with force.
        await images.fail(.detach, with: .diskImageFailed(operation: "detach", detail: "busy"))

        #expect(await cleanup.pendingCount == 2)
        await cleanup.performAll(failed: true)

        #expect(await images.attachedCount == 0)
        #expect(await images.log.suffix(2) == [.detach, .detach])
        #expect(await fileSystem.allPaths(below: "/Temp/Images").isEmpty)
        #expect(await fileSystem.itemExists(at: URL(filePath: "/Keep")))
        #expect(await cleanup.pendingCount == 0)
    }

    // MARK: Tally

    @Test("Warnings come from skipped entries, failed destinations and warning issues")
    func tallyOutcome() {
        let destination = DestinationID()
        var tally = RunTally()
        tally.record(destination, .written(fileName: "a.dmg", bytes: 1))
        #expect(tally.successOutcome == .succeeded)
        #expect(tally.hasWrittenDestination)

        var skipped = tally
        skipped.addSkipped([NodeIssue(nodeID: NodeID(), status: .missing, path: "~/a")])
        #expect(skipped.successOutcome == .succeededWithWarnings)

        var root = tally
        root.issues = [NodeIssue(nodeID: NodeID(), status: .needsRoot, path: "/etc/a")]
        #expect(root.successOutcome == .succeeded)

        var failed = tally
        failed.record(DestinationID(), .failed(.passwordIncorrect))
        #expect(failed.successOutcome == .succeededWithWarnings)
        #expect(failed.firstDestinationError == .passwordIncorrect)
    }
}
