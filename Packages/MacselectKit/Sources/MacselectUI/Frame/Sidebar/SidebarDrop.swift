import Foundation
import MacselectModel

/// Dropping files and folders onto a collection in the sidebar (concept §4.2). Uses the same path as the
/// Services menu and the menu bar icon (`CollectionSourceAdder`): new items at the image root, saved at once,
/// undoable, and applied to the editor's working copy when that collection is open.
struct SidebarDrop {
    let appModel: AppModel

    /// Whether a drag of `urls` can be dropped at all: only file URLs are accepted.
    static func accepts(_ urls: [URL]) -> Bool {
        urls.contains(where: \.isFileURL)
    }

    /// Adds the dropped files and folders to the collection with `collectionID`.
    /// - Returns: what was added; `nil` when nothing usable was dropped or the collection is gone.
    @discardableResult
    func receive(
        _ urls: [URL], on collectionID: CollectionID, editor: EditorModel?, undoManager: UndoManager?
    ) async -> CollectionSourceAdder.Result? {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return nil }
        return await CollectionSourceAdder(appModel: appModel)
            .add(files, to: collectionID, editor: editor, undoManager: undoManager)
    }
}
