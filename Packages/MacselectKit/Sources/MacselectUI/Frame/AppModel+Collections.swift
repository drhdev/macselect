import Foundation
import MacselectModel
import MacselectPorts

/// Creating, changing and deleting collections from the window frame. Every change is saved immediately
/// through `CollectionStoring` (concept §6.1: no "Save" button), registered for undo and passed to the
/// trigger coordinator.
extension AppModel {
    // MARK: Create and delete

    /// Creates an empty collection with a unique name, selects it and returns it.
    @discardableResult
    func createCollection(undoManager: UndoManager?) -> BackupCollection {
        let baseName = String(localized: LocalizedStringResource("New Collection", bundle: .macselectUI))
        let collection = CollectionEditing.newCollection(baseName: baseName, existing: collections)
        insertCollection(
            collection, at: collections.endIndex, undoManager: undoManager,
            actionName: LocalizedStringResource("New Collection", bundle: .macselectUI))
        selectedCollectionID = collection.id
        return collection
    }

    /// Duplicates a collection (with new identifiers) right after the original and selects the copy.
    func duplicateCollection(_ id: CollectionID, undoManager: UndoManager?, editor: EditorModel? = nil) {
        guard let index = collections.firstIndex(where: { $0.id == id }) else { return }
        let original = currentCopy(of: collections[index], editor: editor)
        let name = String(localized: LocalizedStringResource("\(original.name) Copy", bundle: .macselectUI))
        let copy = CollectionEditing.duplicate(original, name: name, existing: collections)
        insertCollection(
            copy, at: index + 1, undoManager: undoManager,
            actionName: LocalizedStringResource("Duplicate Collection", bundle: .macselectUI))
        selectedCollectionID = copy.id
    }

    /// Removes a collection and its file. Undo writes it back. History and keychain items stay untouched.
    func deleteCollection(_ id: CollectionID, undoManager: UndoManager?, editor: EditorModel? = nil) {
        guard let index = collections.firstIndex(where: { $0.id == id }) else { return }
        let removed = currentCopy(of: collections[index], editor: editor)
        var remaining = collections
        remaining.remove(at: index)
        replaceCollections(remaining)
        if selectedCollectionID == nil || selectedCollectionID == id {
            selectedCollectionID = remaining.indices.contains(index) ? remaining[index].id : remaining.last?.id
        }
        removeFromStore(id)
        undoManager?.registerUndo(withTarget: self) { model in
            model.insertCollection(
                removed, at: index, undoManager: undoManager,
                actionName: LocalizedStringResource("Delete Collection", bundle: .macselectUI))
            model.selectedCollectionID = removed.id
        }
        undoManager?.setActionName(LocalizedStringResource("Delete Collection", bundle: .macselectUI))
        collectionsDidChange()
    }

    /// Inserts a collection, saves it and registers its removal as undo.
    func insertCollection(
        _ collection: BackupCollection, at index: Int, undoManager: UndoManager?, actionName: LocalizedStringResource
    ) {
        var updated = collections
        updated.insert(collection, at: min(max(index, 0), updated.endIndex))
        replaceCollections(updated)
        persist(collection)
        undoManager?.registerUndo(withTarget: self) { model in
            model.deleteCollection(collection.id, undoManager: undoManager)
        }
        undoManager?.setActionName(actionName)
        collectionsDidChange()
    }

    // MARK: Change

    /// Sets one property of a collection, saves it and registers the old value for undo. If the collection is
    /// open in `editor`, its working copy gets the same change and is what is saved.
    func updateCollection<Value: Equatable>(
        _ id: CollectionID, _ keyPath: WritableKeyPath<BackupCollection, Value>, to value: Value,
        actionName: LocalizedStringResource, undoManager: UndoManager?, editor: EditorModel? = nil
    ) {
        guard let index = collections.firstIndex(where: { $0.id == id }) else { return }
        var updated = currentCopy(of: collections[index], editor: editor)
        let oldValue = updated[keyPath: keyPath]
        guard oldValue != value else { return }
        updated[keyPath: keyPath] = value
        collections[index] = updated
        if editor?.collection?.id == id { editor?.collection = updated }
        persist(updated)
        undoManager?.registerUndo(withTarget: self) { [weak editor] model in
            model.updateCollection(
                id, keyPath, to: oldValue, actionName: actionName, undoManager: undoManager, editor: editor)
        }
        undoManager?.setActionName(actionName)
        collectionsDidChange()
    }

    /// Renames a collection; blank names are ignored.
    func renameCollection(_ id: CollectionID, to name: String, undoManager: UndoManager?, editor: EditorModel? = nil) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        updateCollection(
            id, \.name, to: trimmed, actionName: LocalizedStringResource("Rename Collection", bundle: .macselectUI),
            undoManager: undoManager, editor: editor)
    }

    // MARK: Import and export

    /// Reads a `.macselect` file, adds the collection and selects it.
    func importCollection(from url: URL, undoManager: UndoManager?) async {
        do {
            let imported = try await services.collections.importCollection(from: url)
            insertCollection(
                imported, at: collections.endIndex, undoManager: undoManager,
                actionName: LocalizedStringResource("Import Collection", bundle: .macselectUI))
            selectedCollectionID = imported.id
        } catch {
            presentedError = error
        }
    }

    /// Adds collections that the collection store has already imported (files opened from the Finder), selects
    /// the last one and registers their removal as one undo step on `undoManager`, which should be the main
    /// window's (`openEditor?.undoManager`) so imports share the editor's undo stack. A collection already in
    /// the list is replaced instead of added twice.
    public func addImportedCollections(_ imported: [BackupCollection], undoManager: UndoManager?) {
        guard !imported.isEmpty else { return }
        undoManager?.beginUndoGrouping()
        for collection in imported {
            if let index = collections.firstIndex(where: { $0.id == collection.id }) {
                collections[index] = collection
            } else {
                insertCollection(
                    collection, at: collections.endIndex, undoManager: undoManager,
                    actionName: LocalizedStringResource("Import Collection", bundle: .macselectUI))
            }
        }
        undoManager?.endUndoGrouping()
        selectedCollectionID = imported.last?.id
        collectionsDidChange()
    }

    /// Writes a collection to a `.macselect` file at the chosen location ("Save As…").
    func exportCollection(_ id: CollectionID, to url: URL, editor: EditorModel? = nil) async {
        guard let collection = collections.first(where: { $0.id == id }) else { return }
        do {
            try await services.collections.export(currentCopy(of: collection, editor: editor), to: url)
        } catch {
            presentedError = error
        }
    }

    // MARK: Split orientation

    /// Switches the editor split and remembers it in the settings.
    func setSplitOrientation(_ orientation: AppSettings.SplitOrientation, editor: EditorModel) {
        editor.splitOrientation = orientation
        guard settings.splitOrientation != orientation else { return }
        settings.splitOrientation = orientation
        let snapshot = settings
        let store = services.settings
        Task {
            do throws(MacselectError) {
                try await store.save(snapshot)
            } catch {
                presentedError = error
            }
        }
    }

    // MARK: Helpers

    /// The newest state of a collection: the editor's working copy if it is open there.
    func currentCopy(of collection: BackupCollection, editor: EditorModel?) -> BackupCollection {
        if let working = editor?.collection, working.id == collection.id { return working }
        return collection
    }

    private func persist(_ collection: BackupCollection) {
        let store = services.collections
        Task(priority: .userInitiated) {
            do throws(MacselectError) {
                try await store.save(collection)
            } catch {
                presentedError = error
            }
        }
    }

    private func removeFromStore(_ id: CollectionID) {
        let store = services.collections
        Task(priority: .userInitiated) {
            do throws(MacselectError) {
                try await store.delete(id)
            } catch {
                presentedError = error
            }
        }
    }

    private func collectionsDidChange() {
        let snapshot = collections
        let triggers = services.triggers
        Task(priority: .utility) {
            await triggers.collectionsDidChange(snapshot)
        }
    }
}
