import MacselectModel
import MacselectUI

/// Shows runs started by triggers in the collection's `RunState`, so sidebar, header and menu bar icon report
/// them like runs the user started. Afterwards the progress is cleared and the newest history entry loaded.
struct AutomaticRunMirror {
    let appModel: AppModel

    func show(_ snapshot: RunProgress) async {
        let state = appModel.runState(for: snapshot.collectionID)
        // A run the user started owns the display; a trigger run queued behind it must not replace it.
        if state.isRunning, state.progress?.runID != snapshot.runID { return }
        guard snapshot.outcome != nil else {
            state.progress = snapshot
            return
        }
        state.progress = nil
        do {
            state.lastRecord = try await appModel.services.history.records(for: snapshot.collectionID, limit: 1).first
        } catch {
            AppLog.runs.error("Reading the history after an automatic run failed: \(error, privacy: .public)")
        }
    }
}
