import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectFileSystem

/// `flock(2)` locks belong to an open file, so two descriptors in one test process conflict just like
/// the app and the command-line tool do.
@Suite struct CollectionRunLockTests {
    @Test func aHeldLockCannotBeTakenTwice() async throws {
        try await TestDirectory.with { directory in
            let lock = CollectionRunLock(temporaryRoot: directory)
            let id = SampleCollections.enpass.id

            let first = try lock.acquire(id)
            #expect(first != nil)
            #expect(try lock.acquire(id) == nil)
            #expect(lock.isAnyHeld())
            #expect(try TestFiles.permissions(of: lock.folder) == 0o700)

            withExtendedLifetime(first) {}
        }
    }

    @Test func releasingTheLockFreesTheCollection() async throws {
        try await TestDirectory.with { directory in
            let lock = CollectionRunLock(temporaryRoot: directory)
            let id = SampleCollections.enpass.id

            var held = try lock.acquire(id)
            #expect(held != nil)
            held = nil

            #expect(!lock.isAnyHeld())
            #expect(try lock.acquire(id) != nil)
        }
    }

    @Test func aRunOfALockedCollectionEndsWithAlreadyRunning() async throws {
        try await TestDirectory.with { directory in
            let lock = CollectionRunLock(temporaryRoot: directory)
            let base = StubRunExecutor()
            let executor = LockingRunExecutor(base: base, lock: lock)
            let collection = SampleCollections.enpass
            let other = try lock.acquire(collection.id)

            let last = await Self.lastProgress(of: executor.run(RunRequest(collection: collection, trigger: .manual)))

            #expect(last?.outcome == .failed(.alreadyRunning(collectionName: collection.name)))
            #expect(base.receivedRequests.isEmpty)
            withExtendedLifetime(other) {}
        }
    }

    @Test func aFinishedRunReleasesItsLock() async throws {
        try await TestDirectory.with { directory in
            let lock = CollectionRunLock(temporaryRoot: directory)
            let executor = LockingRunExecutor(base: StubRunExecutor(), lock: lock)
            let request = RunRequest(collection: SampleCollections.enpass, trigger: .manual)

            let first = await Self.lastProgress(of: executor.run(request))
            #expect(first?.outcome == .succeeded)
            // The relay drops the lock right after finishing the stream; give it a moment.
            var released = false
            for _ in 0..<50 where !released {
                released = !lock.isAnyHeld()
                if !released { try await Task.sleep(for: .milliseconds(10)) }
            }
            #expect(released)

            let second = await Self.lastProgress(of: executor.run(request))
            #expect(second?.outcome == .succeeded)
        }
    }

    private static func lastProgress(of stream: AsyncStream<RunProgress>) async -> RunProgress? {
        var last: RunProgress?
        for await progress in stream { last = progress }
        return last
    }
}
