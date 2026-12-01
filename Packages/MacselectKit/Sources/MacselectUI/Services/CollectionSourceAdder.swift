import Foundation
import MacselectModel
import MacselectPorts

/// Adds files and folders that arrive from outside the window (Services menu, drop onto the menu bar icon)
/// to a collection: as items at the image root, with bookmarks to find moved items again (concept §4.2).
///
/// The change goes through `AppModel.updateCollection`, so it is saved immediately, passed to the triggers
/// and, if the collection is open in `editor`, applied to the editor's working copy as well.
public struct CollectionSourceAdder {
    /// What an addition changed.
    public struct Result: Equatable, Sendable {
        /// Number of new items.
        public var addedCount: Int
        /// Files and folders that were already part of the collection and were left out.
        public var skippedCount: Int
    }

    let appModel: AppModel

    public init(appModel: AppModel) {
        self.appModel = appModel
    }

    /// Adds `urls` to the collection with `collectionID`.
    /// - Parameters:
    ///   - urls: files and folders; other URLs and sources already in the collection are skipped.
    ///   - collectionID: the collection to add to.
    ///   - editor: the window's editor; pass it so an open working copy is not overwritten later.
    ///   - undoManager: registers the addition for ⌘Z when the window is in front.
    /// - Returns: what was added; `nil` if the collection no longer exists or adding failed (the error is
    ///   presented through `AppModel.presentedError`).
    @discardableResult
    public func add(
        _ urls: [URL], to collectionID: CollectionID, editor: EditorModel? = nil, undoManager: UndoManager? = nil
    ) async -> Result? {
        let services = appModel.services
        let home = services.paths.userHome
        guard let stored = appModel.collections.first(where: { $0.id == collectionID }) else { return nil }
        let existing = Self.sourcePathKeys(in: appModel.currentCopy(of: stored, editor: editor).tree, home: home)
        let fresh = Self.newSources(urls, excluding: existing)
        guard !fresh.isEmpty else { return Result(addedCount: 0, skippedCount: urls.count) }

        var nodes: [TreeNode] = []
        for url in fresh {
            let bookmark = try? await services.bookmarks.makeBookmark(for: url)
            nodes.append(.item(ItemNode(source: SourceRef(url: url, home: home, bookmark: bookmark))))
        }
        // The collection may have changed while the bookmarks were made; insert into its newest state.
        guard let current = appModel.collections.first(where: { $0.id == collectionID }) else { return nil }
        let base = appModel.currentCopy(of: current, editor: editor)
        do {
            let tree = try services.treeEditor.insert(nodes, at: .root, in: base.tree)
            let actionName =
                fresh.count == 1
                ? LocalizedStringResource("Add Item", bundle: .macselectUI)
                : LocalizedStringResource("Add Items", bundle: .macselectUI)
            appModel.updateCollection(
                collectionID, \.tree, to: tree, actionName: actionName, undoManager: undoManager, editor: editor)
        } catch {
            appModel.presentedError = error
            return nil
        }
        return Result(addedCount: fresh.count, skippedCount: urls.count - fresh.count)
    }

    // MARK: Pure helpers

    /// The comparable paths of every item and rule source in `tree`.
    static func sourcePathKeys(in tree: [TreeNode], home: URL) -> Set<String> {
        var keys: Set<String> = []
        for node in TargetTreeLookup.allNodes(in: tree) {
            switch node {
            case .item(let item): keys.insert(TargetTreeLookup.pathKey(item.source.resolvedURL(home: home)))
            case .folder, .rule: continue
            }
        }
        return keys
    }

    /// File URLs from `urls` that are not in `existing`, without duplicates, in their original order.
    static func newSources(_ urls: [URL], excluding existing: Set<String>) -> [URL] {
        var seen = existing
        return urls.filter { url in
            guard url.isFileURL else { return false }
            return seen.insert(TargetTreeLookup.pathKey(url)).inserted
        }
    }
}
