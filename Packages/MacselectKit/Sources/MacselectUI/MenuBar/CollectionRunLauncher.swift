import Foundation
import MacselectModel
import MacselectPorts

/// Starts runs from the menu bar and the setup assistant through `RunExecuting` and mirrors the progress
/// into the collection's `RunState`. Contains no run logic of its own.
struct CollectionRunLauncher {
    let appModel: AppModel

    /// Whether the collection can be started without asking for a password first.
    func canStartUnattended(_ collection: BackupCollection) -> Bool {
        !collection.action.askPasswordEachRun && !collection.destinations.isEmpty
            && !appModel.runState(for: collection.id).isRunning
    }

    /// Starts a run unless one is already running.
    /// - Parameters:
    ///   - collection: the collection to back up.
    ///   - trigger: `.menuBar` or `.manual`.
    ///   - password: only for collections that ask for the password on every run.
    /// - Returns: the task following the progress stream; finished when the run has ended.
    @discardableResult
    func start(_ collection: BackupCollection, trigger: RunTrigger, password: SecretData? = nil) -> Task<Void, Never>? {
        let state = appModel.runState(for: collection.id)
        guard !state.isRunning else { return nil }
        let stream = appModel.services.runner.run(
            RunRequest(collection: collection, trigger: trigger, password: password))
        let history = appModel.services.history
        let clock = appModel.services.clock
        return Task(priority: .userInitiated) {
            var last: RunProgress?
            for await progress in stream {
                state.progress = progress
                last = progress
            }
            state.progress = nil
            let record = try? await history.records(for: collection.id, limit: 1).first
            if let record, record.id == last?.runID || last == nil {
                state.lastRecord = record
            } else if let last, let outcome = last.outcome {
                state.lastRecord = Self.record(
                    from: last, outcome: outcome, collection: collection, trigger: trigger, now: clock.now)
            }
        }
    }

    /// Starts every collection that can run without a password prompt ("Back Up All Now").
    /// - Returns: the number of runs started.
    @discardableResult
    func startAll() -> Int {
        var started = 0
        for collection in appModel.collections where canStartUnattended(collection) {
            if start(collection, trigger: .menuBar) != nil { started += 1 }
        }
        return started
    }

    /// Fills missing last records from the history, e.g. right after launch.
    func refreshLastRecords() async {
        let history = appModel.services.history
        for collection in appModel.collections {
            let state = appModel.runState(for: collection.id)
            guard state.lastRecord == nil, !state.isRunning else { continue }
            if let record = try? await history.records(for: collection.id, limit: 1).first {
                state.lastRecord = record
            }
        }
    }

    /// A stand-in record when the history has none yet, so the status shows the result of the run just finished.
    private static func record(
        from progress: RunProgress, outcome: RunOutcome, collection: BackupCollection, trigger: RunTrigger, now: Date
    ) -> RunRecord {
        RunRecord(
            id: progress.runID, collectionID: collection.id, trigger: trigger, startedAt: now, finishedAt: now,
            outcome: outcome, fileCount: progress.completedFiles, totalBytes: progress.completedBytes,
            destinations: [], issues: [], password: PasswordStamp(ref: collection.action.password, version: 0))
    }
}
