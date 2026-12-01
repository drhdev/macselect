import Foundation
import MacselectModel
import MacselectPorts
import Observation

/// App-wide state: collections, selection, run states, settings and the error to present.
/// Behavior beyond loading is added by the frame and run packages in their own extensions.
@Observable
public final class AppModel {
    @ObservationIgnored public let services: ServiceContainer

    public var collections: [BackupCollection] = []
    public var selectedCollectionID: CollectionID?
    public private(set) var runStates: [CollectionID: RunState] = [:]
    public var settings = AppSettings()
    /// Collection files that could not be read on the last load.
    public var loadFailures: [MacselectError] = []
    /// The error currently shown to the user.
    public var presentedError: MacselectError?
    /// The main window's editor while the window is open, so files added from outside (Services menu, drop on
    /// the menu bar icon) also reach its working copy and its undo stack.
    @ObservationIgnored public weak var openEditor: EditorModel?
    /// Opens (or brings forward) the main window; set by the always-present menu bar label, so code outside
    /// SwiftUI, such as a click on a notification, can open the window when none is shown.
    @ObservationIgnored public private(set) var openMainWindow: (() -> Void)?

    /// Remembers how to open the main window (see `openMainWindow`).
    func setMainWindowOpener(_ opener: @escaping () -> Void) {
        openMainWindow = opener
    }
    public private(set) var isLoaded = false
    /// The one load of the stores; see `load()`.
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    public init(services: ServiceContainer) {
        self.services = services
    }

    public var selectedCollection: BackupCollection? {
        guard let selectedCollectionID else { return nil }
        return collections.first { $0.id == selectedCollectionID }
    }

    /// Returns the run state for a collection; idle if unknown.
    public func runState(for id: CollectionID) -> RunState {
        runStates[id] ?? RunState(collectionID: id)
    }

    /// Loads settings and collections from the stores, once. Later and concurrent calls await the same load, so
    /// launch code and windows can call it freely and a later call never replaces collections added meanwhile.
    public func load() async {
        if let loadTask {
            await loadTask.value
            return
        }
        let task = Task { await performLoad() }
        loadTask = task
        await task.value
    }

    private func performLoad() async {
        var loadedSettings = settings
        do {
            loadedSettings = try await services.settings.load()
        } catch {
            presentedError = error
        }
        let result = await services.collections.loadAll()
        settings = loadedSettings
        replaceCollections(result.collections)
        loadFailures = result.failures
        if selectedCollectionID == nil { selectedCollectionID = collections.first?.id }
        isLoaded = true
    }

    /// Replaces the collection list and keeps run states in sync with it.
    public func replaceCollections(_ newCollections: [BackupCollection]) {
        collections = newCollections
        let ids = Set(newCollections.map(\.id))
        runStates = runStates.filter { ids.contains($0.key) }
        for id in ids where runStates[id] == nil {
            runStates[id] = RunState(collectionID: id)
        }
        if let selectedCollectionID, !ids.contains(selectedCollectionID) {
            self.selectedCollectionID = newCollections.first?.id
        }
    }
}
