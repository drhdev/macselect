import Foundation
import MacselectModel
import MacselectPorts
import os

/// Wraps a run executor so each run holds its collection's `CollectionRunLock` for its whole duration.
/// A run of a collection another process is backing up ends at once with `alreadyRunning`.
public struct LockingRunExecutor: RunExecuting {
    private static let logger = Logger(subsystem: "local.macselect", category: "FileSystem")

    private let base: any RunExecuting
    private let lock: CollectionRunLock

    /// - Parameters:
    ///   - base: the real executor.
    ///   - lock: the lock shared with the other macselect processes.
    public init(base: any RunExecuting, lock: CollectionRunLock) {
        self.base = base
        self.lock = lock
    }

    public func run(_ request: RunRequest) -> AsyncStream<RunProgress> {
        let held: CollectionRunLock.Held?
        do {
            held = try lock.acquire(request.collection.id)
        } catch {
            // Without a lock file the run still goes ahead; only the protection against a parallel process is lost.
            Self.logger.error("Run lock unavailable: \(error.technicalDetail ?? "", privacy: .private)")
            return base.run(request)
        }
        guard let held else {
            Self.logger.info("Collection is being backed up by another macselect process")
            return Self.finished(request, outcome: .failed(.alreadyRunning(collectionName: request.collection.name)))
        }
        let upstream = base.run(request)
        let (stream, continuation) = AsyncStream.makeStream(
            of: RunProgress.self, bufferingPolicy: .bufferingNewest(128))
        // Relays until the run itself ends, even if nobody listens any more: the lock lasts as long as the run.
        Task {
            for await progress in upstream { continuation.yield(progress) }
            continuation.finish()
            withExtendedLifetime(held) {}
        }
        return stream
    }

    public func cancel(_ collection: CollectionID) async {
        await base.cancel(collection)
    }

    public func isRunning(_ collection: CollectionID) async -> Bool {
        await base.isRunning(collection)
    }

    private static func finished(_ request: RunRequest, outcome: RunOutcome) -> AsyncStream<RunProgress> {
        AsyncStream { continuation in
            continuation.yield(
                RunProgress(runID: RunID(), collectionID: request.collection.id, phase: .finished, outcome: outcome))
            continuation.finish()
        }
    }
}
