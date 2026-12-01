import Foundation
import MacselectModel

/// "Try Again" after a failed run (concept §6.1 principle 5: errors say what to do, with a "Try Again"
/// button). Starts the same collection again through `AppModel.startRun(for:trigger:password:)`, with the
/// newest state of the collection (the editor's working copy when it is open there).
struct RunRetry {
    /// What pressing "Try Again" did.
    enum Outcome: Equatable {
        /// The run was started.
        case started
        /// The collection asks for its password on every run; show `RunPasswordPrompt` for it.
        case needsPassword(BackupCollection)
        /// Nothing to start: the collection is gone, has no destination or is already running.
        case unavailable
    }

    let appModel: AppModel

    /// Whether "Try Again" is shown for an outcome: only failures can be tried again.
    static func offersRetry(after outcome: RunOutcome?) -> Bool {
        if case .failed = outcome { return true }
        return false
    }

    /// Whether the collection can be started again right now.
    func canRetry(_ id: CollectionID) -> Bool {
        guard let collection = collection(id) else { return false }
        return !collection.destinations.isEmpty && !appModel.runState(for: id).isRunning
    }

    /// Starts the collection again, or asks for its password first.
    @discardableResult
    func retry(_ id: CollectionID) -> Outcome {
        guard canRetry(id), let collection = collection(id) else { return .unavailable }
        if collection.action.askPasswordEachRun { return .needsPassword(collection) }
        return appModel.startRun(for: collection, trigger: .manual) == nil ? .unavailable : .started
    }

    private func collection(_ id: CollectionID) -> BackupCollection? {
        guard let stored = appModel.collections.first(where: { $0.id == id }) else { return nil }
        return appModel.currentCopy(of: stored, editor: appModel.openEditor)
    }
}
