import Foundation
import MacselectModel

/// Applies the edits of the "Options…" sheet through `AppModel.updateCollection`, so every change is saved
/// at once, passed to the triggers and undoable with its own action name.
struct CollectionOptionsEditor {
    let collectionID: CollectionID
    let appModel: AppModel
    let editor: EditorModel?
    let undoManager: UndoManager?

    // MARK: Image

    /// Single DMG per run or continuous sparse bundle (concept §12.2).
    func setMode(_ mode: Action.Mode) {
        update(\.action.mode, to: mode, actionName: LocalizedStringResource("Change Image Type", bundle: .macselectUI))
    }

    /// Continuous mode only: a full image every `weeks` weeks, `nil` for never.
    func setFullImageEveryWeeks(_ weeks: Int?) {
        let clamped = weeks.map {
            min(
                max($0, CollectionOptions.fullImageWeeksRange.lowerBound),
                CollectionOptions.fullImageWeeksRange.upperBound)
        }
        update(
            \.action.fullImageEveryWeeks, to: clamped,
            actionName: LocalizedStringResource("Change Full Image Interval", bundle: .macselectUI))
    }

    /// Stores a template the caller has validated; blank text is ignored.
    func setFileNameTemplate(_ template: String) {
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update(
            \.action.fileNameTemplate, to: trimmed,
            actionName: LocalizedStringResource("Change File Name", bundle: .macselectUI))
    }

    func setCompression(_ compression: Action.Compression) {
        update(
            \.action.compression, to: compression,
            actionName: LocalizedStringResource("Change Compression", bundle: .macselectUI))
    }

    func setVerification(_ verification: Action.Verification) {
        update(
            \.action.verification, to: verification,
            actionName: LocalizedStringResource("Change Verification", bundle: .macselectUI))
    }

    // MARK: Target tree

    /// What happens to items dropped onto the image root (concept §6.0).
    func setRootDrop(_ rootDrop: MacselectModel.Layout.RootDrop) {
        update(
            \.layout.rootDrop, to: rootDrop,
            actionName: LocalizedStringResource("Change Top-Level Placement", bundle: .macselectUI))
    }

    // MARK: Helpers

    private func update<Value: Equatable>(
        _ keyPath: WritableKeyPath<BackupCollection, Value>, to value: Value, actionName: LocalizedStringResource
    ) {
        appModel.updateCollection(
            collectionID, keyPath, to: value, actionName: actionName, undoManager: undoManager, editor: editor)
    }
}
