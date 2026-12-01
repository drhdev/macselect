import Foundation
import MacselectModel
import MacselectPorts
import Synchronization
import os

/// Executes runs of collections (concept §7.3), one queue per collection.
///
/// The stream of a run keeps delivering until the final snapshot with the `outcome`, also when the
/// listener stops reading; only `cancel(_:)` stops a run. Cancellation and errors leave nothing behind:
/// temporary images are detached and deleted, `.partial` files removed and destinations released.
public final class RunExecutor: RunExecuting {
    /// Snapshots kept for a slow listener; the newest (including the final one) always survive.
    static let bufferSize = 128

    private static let logger = Logger(subsystem: "local.macselect", category: "run")

    private let dependencies: RunDependencies
    private let queues = Mutex<[CollectionID: RunQueue]>([:])

    public init(dependencies: RunDependencies) {
        self.dependencies = dependencies
    }

    /// Starts the run or puts it behind the active run of the same collection.
    /// - Parameter request: collection, trigger and optionally the password entered for this run.
    /// - Returns: progress snapshots; the last one carries the outcome.
    public func run(_ request: RunRequest) -> AsyncStream<RunProgress> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: RunProgress.self, bufferingPolicy: .bufferingNewest(Self.bufferSize))
        let job = RunJob(request: request, runID: RunID(), continuation: continuation, dependencies: dependencies)
        let queue = queue(for: request.collection.id)
        // Starts synchronously up to the hop onto the queue, so submissions keep their order.
        Task.immediate(priority: job.priority) {
            await queue.submit(job)
        }
        return stream
    }

    /// Cancels the active and the waiting run of a collection.
    public func cancel(_ collection: CollectionID) async {
        let queue = queues.withLock { $0[collection] }
        await queue?.cancelAll()
    }

    /// Whether a run of the collection is active.
    public func isRunning(_ collection: CollectionID) async -> Bool {
        let queue = queues.withLock { $0[collection] }
        return await queue?.isBusy ?? false
    }

    /// Number of runs waiting behind the active one, for tests.
    func waitingCount(_ collection: CollectionID) async -> Int {
        let queue = queues.withLock { $0[collection] }
        return await queue?.waitingCount ?? 0
    }

    /// Crash safety: detaches images left attached from the temporary folder and deletes the folder's
    /// content. Call once at launch, before the first run.
    public func removeOrphanedTemporaryImages() async {
        let folder = dependencies.paths.temporaryImagesDirectory.path(percentEncoded: false)
        let prefix = folder.hasSuffix("/") ? folder : folder + "/"
        do {
            for image in try await dependencies.images.attachedImages()
            where image.imageURL.path(percentEncoded: false).hasPrefix(prefix) {
                try await dependencies.images.detach(image, force: true)
            }
            try await dependencies.fileWriter.removeItem(at: dependencies.paths.temporaryImagesDirectory)
        } catch {
            Self.logger.error("Removing orphaned images failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func queue(for collection: CollectionID) -> RunQueue {
        queues.withLock { queues in
            if let queue = queues[collection] { return queue }
            let queue = RunQueue()
            queues[collection] = queue
            return queue
        }
    }
}
