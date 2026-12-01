import Foundation
import MacselectModel
import MacselectPorts

/// The entry point of the App Intents in `App/Intents` (Shortcuts "Back Up Collection"). Runs start through
/// `AppModel.startRun`, the single place that starts runs, so window and menu bar show their progress.
extension AppModel {
    /// Why a Shortcuts run could not start.
    public enum ShortcutRunRefusal: Error, Equatable, Sendable {
        case collectionNotFound
        /// The collection asks for its password on every run; Shortcuts cannot enter it.
        case asksForPassword(collectionName: String)
        case noDestinations(collectionName: String)
        case alreadyRunning(collectionName: String)
    }

    /// Starts a backup of the collection for Shortcuts.
    /// - Returns: the task following the run; it ends after the final snapshot.
    public func startShortcutRun(for id: CollectionID) async throws(ShortcutRunRefusal) -> Task<Void, Never> {
        if !isLoaded { await load() }
        guard let collection = collections.first(where: { $0.id == id }) else { throw .collectionNotFound }
        if collection.action.askPasswordEachRun { throw .asksForPassword(collectionName: collection.name) }
        if collection.destinations.isEmpty { throw .noDestinations(collectionName: collection.name) }
        guard let task = startRun(for: collection, trigger: .shortcut) else {
            throw .alreadyRunning(collectionName: collection.name)
        }
        return task
    }

    /// The outcome of the collection's latest run, once it has finished.
    public func latestOutcome(for id: CollectionID) -> RunOutcome? {
        let state = runState(for: id)
        return state.progress?.outcome ?? state.lastRecord?.outcome
    }

    /// The collections for the Shortcuts picker, loading them first if the app was just launched.
    public func collectionsForShortcuts() async -> [BackupCollection] {
        if !isLoaded { await load() }
        return collections
    }
}
