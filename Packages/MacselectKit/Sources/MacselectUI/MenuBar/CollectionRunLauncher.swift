import Foundation
import MacselectModel
import MacselectPorts

/// Starts runs from the menu bar and the setup assistant. Delegates to `AppModel.startRun(for:trigger:password:)`,
/// the single place that starts runs and mirrors their progress into the collection's `RunState`.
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
        appModel.startRun(for: collection, trigger: trigger, password: password)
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
        await appModel.refreshMissingLastRecords()
    }
}
