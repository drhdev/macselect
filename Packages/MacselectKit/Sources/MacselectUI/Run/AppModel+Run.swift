import Foundation
import MacselectModel
import MacselectPorts

/// Starting, following and cancelling runs. The progress lands in the collection's `RunState`, so only the
/// views reading that state redraw. The executor already throttles to about ten snapshots per second.
extension AppModel {
    /// Starts a run unless one is already running for the collection.
    /// - Parameters:
    ///   - collection: The newest state of the collection, e.g. the editor's working copy.
    ///   - trigger: What started the run, recorded in the history.
    ///   - password: The password entered for this run when the collection asks on every run.
    /// - Returns: The task following the run; it ends after the final snapshot.
    @discardableResult
    func startRun(
        for collection: BackupCollection, trigger: RunTrigger = .manual, password: SecretData? = nil
    ) -> Task<Void, Never>? {
        let state = runState(for: collection.id)
        guard !state.isRunning else { return nil }
        let request = RunRequest(collection: collection, trigger: trigger, password: password)
        let stream = services.runner.run(request)
        // Immediate feedback until the executor sends its first snapshot.
        state.progress = RunProgress(runID: RunID(), collectionID: collection.id, phase: .resolving)
        let priority: TaskPriority = request.isUserInitiated ? .userInitiated : .utility
        return Task(priority: priority) {
            var finalProgress: RunProgress?
            for await progress in stream {
                state.progress = progress
                finalProgress = progress
            }
            if finalProgress?.outcome == nil { state.progress = nil }
            await refreshLastRecord(for: collection.id)
        }
    }

    /// Asks the executor to cancel the collection's run. The executor cleans up and sends `cancelled`.
    func cancelRun(for id: CollectionID) {
        let runner = services.runner
        Task(priority: .userInitiated) {
            await runner.cancel(id)
        }
    }

    /// Hides the result of the finished run in the progress area.
    func dismissRunResult(for id: CollectionID) {
        let state = runState(for: id)
        guard !state.isRunning else { return }
        state.progress = nil
    }

    /// Loads the most recent history entry of a collection into its run state.
    func refreshLastRecord(for id: CollectionID) async {
        do {
            let record = try await services.history.records(for: id, limit: 1).first
            runState(for: id).lastRecord = record
        } catch {
            presentedError = error
        }
    }

    /// Loads the most recent history entry of every collection that has none yet.
    func refreshMissingLastRecords() async {
        for collection in collections where runState(for: collection.id).lastRecord == nil {
            if Task.isCancelled { return }
            await refreshLastRecord(for: collection.id)
        }
    }
}
