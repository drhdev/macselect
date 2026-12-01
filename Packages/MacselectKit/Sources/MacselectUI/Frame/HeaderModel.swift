import MacselectModel
import Observation
import SwiftUI

/// Per-window state of the header: which popover or sheet is open. Shared with the menu commands through
/// `FocusedValues.headerModel`, so menu items can open the same popovers.
@Observable
final class HeaderModel {
    var isWherePresented = false
    var isWhenPresented = false
    var isHistoryPresented = false
    /// The "Options…" sheet of the open collection (image type, file name, compression, check, top level).
    var isOptionsPresented = false
    var isFolderPickerPresented = false
    /// Collection waiting for its password before the run starts.
    var passwordPromptCollection: BackupCollection?

    /// "Back Up Now": asks for the password first when the collection wants it on every run.
    func backUpNow(_ collection: BackupCollection, appModel: AppModel) {
        guard !appModel.runState(for: collection.id).isRunning else { return }
        if collection.action.askPasswordEachRun {
            passwordPromptCollection = collection
        } else {
            appModel.startRun(for: collection)
        }
    }

    /// Whether "Back Up Now" can run: a destination exists and no run is going on.
    static func canBackUp(_ collection: BackupCollection?, appModel: AppModel) -> Bool {
        guard let collection else { return false }
        return !collection.destinations.isEmpty && !appModel.runState(for: collection.id).isRunning
    }
}

// MARK: - Focused values

extension FocusedValues {
    /// The app model of the focused main window.
    @Entry var macselectAppModel: AppModel?
    /// The editor of the focused main window.
    @Entry var macselectEditor: EditorModel?
    /// The header state of the focused main window; `nil` while no collection is open.
    @Entry var headerModel: HeaderModel?
}
