import Foundation
import MacselectModel
import MacselectPorts

/// "Include macselect's Configuration…" (concept §12.1, gap 8) and the default freshness warning
/// (concept §4.4, gap 15).
extension SettingsModel {
    /// The result of the last inclusion, for a short confirmation in the window.
    enum ConfigurationInclusionResult: Hashable {
        case added(count: Int, collectionName: String)
        case alreadyIncluded(collectionName: String)
        /// Neither the collection files nor the settings exist on disk yet.
        case notFound
    }

    /// Collections the configuration can be added to, sorted by name.
    var inclusionTargets: [BackupCollection] {
        appModel.collections.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Adds macselect's collection files and settings as fixed entries to a collection, with one undo step.
    ///
    /// Only entries that exist on disk and are not in the collection yet are added. The change goes through
    /// `AppModel.updateCollection`, so it is saved, passed to the triggers and applied to the editor's
    /// working copy when the collection is open there.
    /// - Parameters:
    ///   - collectionID: the collection the user picked.
    ///   - undoManager: used only while the main window is closed. With the main window open, the undo step is
    ///     registered on its undo manager, the one the editor uses for its own tree changes, so all changes of
    ///     the collection share one ordered undo stack.
    func includeConfiguration(in collectionID: CollectionID, undoManager: UndoManager?) async {
        let services = appModel.services
        let editor = appModel.openEditor
        let undoManager = editor?.undoManager ?? undoManager
        let home = services.paths.userHome
        var present: [URL] = []
        for url in ConfigurationInclusion.configurationURLs(paths: services.paths) {
            if await services.fileSystem.itemExists(at: url) { present.append(url) }
        }
        guard !present.isEmpty else {
            configurationInclusion = .notFound
            return
        }
        guard let stored = appModel.collections.first(where: { $0.id == collectionID }) else { return }
        let existing = CollectionSourceAdder.sourcePathKeys(
            in: appModel.currentCopy(of: stored, editor: editor).tree, home: home)
        let fresh = CollectionSourceAdder.newSources(present, excluding: existing)
        guard !fresh.isEmpty else {
            configurationInclusion = .alreadyIncluded(collectionName: stored.name)
            return
        }
        var bookmarks: [URL: Data] = [:]
        for url in fresh {
            bookmarks[url] = try? await services.bookmarks.makeBookmark(for: url)
        }
        // The collection may have changed while the bookmarks were made; insert into its newest state.
        guard let current = appModel.collections.first(where: { $0.id == collectionID }) else { return }
        do throws(MacselectError) {
            let tree = try ConfigurationInclusion.tree(
                adding: fresh, to: appModel.currentCopy(of: current, editor: editor).tree, home: home,
                bookmarks: bookmarks, treeEditor: services.treeEditor)
            appModel.updateCollection(
                collectionID, \.tree, to: tree,
                actionName: LocalizedStringResource("Include macselect's Configuration", bundle: .macselectUI),
                undoManager: undoManager, editor: editor)
            configurationInclusion = .added(count: fresh.count, collectionName: current.name)
        } catch {
            self.error = error
        }
    }

    // MARK: Freshness warning

    /// Allowed values of the default freshness warning, in days.
    static let freshnessDays = 1...3650
    /// Suggested when the warning is switched on.
    static let defaultFreshnessDays = 30

    /// Sets the freshness warning for rules without a maximum age of their own; `nil` turns it off.
    /// Values outside `freshnessDays` are clamped.
    ///
    /// The value changes in memory at once, so quick stepper clicks build on each other; saves run strictly in
    /// order. The open editor resolves its preview again with the new default.
    /// - Returns: the save, for callers that wait for it; `nil` when nothing changed.
    @discardableResult
    func setDefaultMaxAgeDays(_ days: Int?) -> Task<Void, Never>? {
        let clamped = days.map { min(max($0, Self.freshnessDays.lowerBound), Self.freshnessDays.upperBound) }
        guard clamped != settings.defaultMaxAgeDays else { return nil }
        appModel.settings.defaultMaxAgeDays = clamped
        let snapshot = appModel.settings
        let store = appModel.services.settings
        let previous = freshnessSaveTask
        let task = Task(priority: .userInitiated) {
            await previous?.value
            do throws(MacselectError) {
                try await store.save(snapshot)
            } catch {
                self.error = error
            }
        }
        freshnessSaveTask = task
        if let editor = appModel.openEditor {
            editor.collectionDidChange(appModel: appModel, services: appModel.services)
        }
        return task
    }
}
