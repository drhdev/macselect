import Foundation
import MacselectModel

/// Symbol and color of a collection in the sidebar (concept §6.2).
extension AppModel {
    /// Gives a collection another sidebar symbol; saved immediately and undoable.
    func setSymbol(_ symbol: String, of id: CollectionID, undoManager: UndoManager?, editor: EditorModel? = nil) {
        guard !symbol.isEmpty else { return }
        updateCollection(
            id, \.symbol, to: symbol, actionName: LocalizedStringResource("Change Symbol", bundle: .macselectUI),
            undoManager: undoManager, editor: editor)
    }

    /// Gives a collection another color; saved immediately and undoable.
    func setColor(_ color: CollectionColor, of id: CollectionID, undoManager: UndoManager?, editor: EditorModel? = nil)
    {
        updateCollection(
            id, \.color, to: color, actionName: LocalizedStringResource("Change Color", bundle: .macselectUI),
            undoManager: undoManager, editor: editor)
    }
}
