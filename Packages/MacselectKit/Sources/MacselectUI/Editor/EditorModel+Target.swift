import Foundation
import MacselectModel
import MacselectPorts

/// Behavior of the target pane (work package B5): editing the image's tree with undo, adding sources,
/// "Reassign…" and rule suggestions. Every change of the tree goes through `TreeEditing` and through
/// `replaceTree(with:actionName:)`, which registers undo with the window's undo manager.
///
/// Linking with the source pane and resolution live in `EditorModel+TargetLinking.swift`.
extension EditorModel {
    // MARK: - Reading

    /// The tree of the collection being edited; empty without a collection.
    var targetTree: [TreeNode] { collection?.tree ?? [] }

    /// The node with `id` in the current tree.
    func targetNode(_ id: NodeID) -> TreeNode? {
        TargetTreeLookup.node(id, in: targetTree)
    }

    /// The selected node when exactly one is selected.
    var selectedTargetNode: TreeNode? {
        guard targetSelection.count == 1, let id = targetSelection.first else { return nil }
        return targetNode(id)
    }

    /// Where new entries go: into the selected folder, after a selected entry, or at the end of the root.
    var insertionPosition: TreePosition {
        guard let node = selectedTargetNode else { return .root }
        if case .folder = node { return TreePosition(parent: node.id) }
        guard let location = TargetTreeLookup.location(of: node.id, in: targetTree) else { return .root }
        return TreePosition(parent: location.parent, index: location.index + 1)
    }

    /// Where a drop onto a row places the items: inside a folder, or before an item or rule.
    func dropPosition(onto id: NodeID) -> TreePosition {
        if case .folder = targetNode(id) { return TreePosition(parent: id) }
        guard let location = TargetTreeLookup.location(of: id, in: targetTree) else { return .root }
        return TreePosition(parent: location.parent, index: location.index)
    }

    // MARK: - Undoable tree changes

    /// Replaces the tree and registers the inverse change with the undo manager. Does nothing when the tree
    /// is unchanged. Undo is ignored once another collection is being edited.
    func replaceTree(with newTree: [TreeNode], actionName: LocalizedStringResource) {
        guard let collectionID = collection?.id, let oldTree = collection?.tree, oldTree != newTree else { return }
        collection?.tree = newTree
        pruneTargetState()
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                guard model.collection?.id == collectionID else { return }
                model.replaceTree(with: oldTree, actionName: actionName)
            }
        }
        undoManager.setActionName(String(localized: actionName))
    }

    /// Runs `edit` on the current tree and applies the result as one undo step.
    func applyTreeEdit(
        _ actionName: LocalizedStringResource, _ edit: ([TreeNode]) throws(MacselectError) -> [TreeNode]
    ) throws(MacselectError) {
        guard let tree = collection?.tree else { return }
        replaceTree(with: try edit(tree), actionName: actionName)
    }

    /// Drops selection, rename and reassign state that refers to nodes no longer in the tree.
    private func pruneTargetState() {
        let ids = Set(TargetTreeLookup.allNodes(in: targetTree).map(\.id))
        if !targetSelection.isSubset(of: ids) { targetSelection.formIntersection(ids) }
        if !expandedFolderIDs.isSubset(of: ids) { expandedFolderIDs.formIntersection(ids) }
        if !highlightedNodeIDs.isSubset(of: ids) { highlightedNodeIDs.formIntersection(ids) }
        if let renamingNodeID, !ids.contains(renamingNodeID) { self.renamingNodeID = nil }
        if let reassigningNodeID, !ids.contains(reassigningNodeID) { self.reassigningNodeID = nil }
    }

    // MARK: - Folders and names

    /// Creates a folder at the insertion position (⌘⇧N), selects it and starts renaming it.
    @discardableResult
    func createTargetFolder(using treeEditor: any TreeEditing) throws(MacselectError) -> NodeID? {
        guard let tree = collection?.tree else { return nil }
        let position = insertionPosition
        let siblings = TargetTreeLookup.children(of: position.parent, in: tree) ?? []
        let name = TargetTreeLookup.uniqueName(String(localized: "New Folder", bundle: .module), among: siblings)
        let result = try treeEditor.createFolder(named: name, at: position, in: tree)
        replaceTree(with: result.tree, actionName: LocalizedStringResource("New Folder", bundle: .macselectUI))
        if let parent = position.parent { expandedFolderIDs.insert(parent) }
        targetSelection = [result.folderID]
        renamingNodeID = result.folderID
        return result.folderID
    }

    /// Starts inline renaming of the single selected node.
    func beginRenamingSelection() {
        guard let node = selectedTargetNode else { return }
        renamingNodeID = node.id
    }

    /// Ends inline renaming; renames when the name changed.
    func renameTargetNode(_ id: NodeID, to name: String, using treeEditor: any TreeEditing) throws(MacselectError) {
        if renamingNodeID == id { renamingNodeID = nil }
        guard let node = targetNode(id), name != node.displayName else { return }
        try applyTreeEdit(LocalizedStringResource("Rename", bundle: .macselectUI)) { tree throws(MacselectError) in
            try treeEditor.rename(id, to: name, in: tree)
        }
    }

    /// Applies the suggested name of a conflict (e.g. `config (ssh)`) to the second entry claiming the path.
    func applySuggestedName(of conflict: PathConflict, using treeEditor: any TreeEditing) throws(MacselectError) {
        let renamable = conflict.nodeIDs.dropFirst().first { id in
            guard let node = targetNode(id) else { return false }
            if case .rule = node { return false }
            return true
        }
        guard let renamable else { return }
        try renameTargetNode(renamable, to: conflict.suggestedName, using: treeEditor)
    }

    // MARK: - Moving and removing

    /// Moves nodes to a new position (drag and drop inside the tree).
    func moveTargetNodes(_ ids: [NodeID], to position: TreePosition, using treeEditor: any TreeEditing)
        throws(MacselectError)
    {
        guard !ids.isEmpty else { return }
        try applyTreeEdit(LocalizedStringResource("Move", bundle: .macselectUI)) { tree throws(MacselectError) in
            try treeEditor.move(ids, to: position, in: tree)
        }
        if let parent = position.parent { expandedFolderIDs.insert(parent) }
    }

    /// Removes the selected nodes from the image (Delete key). The source is never touched.
    func removeSelectedTargetNodes(using treeEditor: any TreeEditing) {
        guard !targetSelection.isEmpty, let tree = collection?.tree else { return }
        let ids = TargetTreeLookup.allNodes(in: tree).map(\.id).filter(targetSelection.contains)
        replaceTree(
            with: treeEditor.remove(ids, from: tree),
            actionName: LocalizedStringResource("Remove", bundle: .macselectUI)
        )
        targetSelection = []
    }

    /// Replaces a node by an edited copy with the same ID at the same place (rule sentence, exclude patterns).
    func replaceTargetNode(_ node: TreeNode, using treeEditor: any TreeEditing) throws(MacselectError) {
        guard let tree = collection?.tree, let existing = TargetTreeLookup.node(node.id, in: tree), existing != node,
            let location = TargetTreeLookup.location(of: node.id, in: tree)
        else { return }
        let position = TreePosition(parent: location.parent, index: location.index)
        let newTree = try treeEditor.insert([node], at: position, in: treeEditor.remove([node.id], from: tree))
        let actionName =
            if case .rule = node {
                LocalizedStringResource("Edit Rule", bundle: .macselectUI)
            } else {
                LocalizedStringResource("Change Exclusions", bundle: .macselectUI)
            }
        replaceTree(with: newTree, actionName: actionName)
    }

    // MARK: - Adding sources

    /// Adds files and folders from the Mac as items at `position`, with bookmarks to find moved items again.
    /// Selects the new items and, for a single file, asks `RuleSuggesting` for a rule suggestion.
    func addSources(_ urls: [URL], at position: TreePosition, services: ServiceContainer) async throws(MacselectError) {
        guard let collectionID = collection?.id, !urls.isEmpty else { return }
        let home = services.paths.userHome
        var nodes: [TreeNode] = []
        for url in urls {
            let bookmark = try? await services.bookmarks.makeBookmark(for: url)
            nodes.append(.item(ItemNode(source: SourceRef(url: url, home: home, bookmark: bookmark))))
        }
        guard collection?.id == collectionID else { return }
        let actionName =
            urls.count == 1
            ? LocalizedStringResource("Add Item", bundle: .macselectUI)
            : LocalizedStringResource("Add Items", bundle: .macselectUI)
        try applyTreeEdit(actionName) { tree throws(MacselectError) in
            try services.treeEditor.insert(nodes, at: position, in: tree)
        }
        if let parent = position.parent { expandedFolderIDs.insert(parent) }
        targetSelection = Set(nodes.map(\.id))
        if let url = urls.first, urls.count == 1 {
            await suggestRule(for: url, services: services)
        } else {
            ruleSuggestion = nil
        }
        await noteRootFiles(among: urls, using: services.fileSystem)
    }

    /// "→ Add" (⌘→): adds the source selection at the insertion position.
    func addSelectedSources(services: ServiceContainer) async throws(MacselectError) {
        let urls = sourceSelection.sorted { $0.path(percentEncoded: false) < $1.path(percentEncoded: false) }
        try await addSources(urls, at: insertionPosition, services: services)
    }

    /// Handles a drop onto the tree: nodes are moved, files from the source or the Finder are added.
    /// Dragging one of several selected nodes moves the whole selection.
    /// - Parameters:
    ///   - items: the dropped nodes and files.
    ///   - position: where they go.
    ///   - services: the services for bookmarks, file metadata and tree edits.
    ///   - creatingRules: `true` for a drag with ⌥ held: dropped folders become rules from the active
    ///     filter instead of fixed folder entries (D3).
    /// - Throws: the error of the tree edit.
    func handleTargetDrop(
        _ items: [TargetDropItem], at position: TreePosition, services: ServiceContainer, creatingRules: Bool = false
    ) async throws(MacselectError) {
        var nodeIDs = items.compactMap(\.nodeID)
        if nodeIDs.contains(where: targetSelection.contains) {
            nodeIDs = TargetTreeLookup.allNodes(in: targetTree).map(\.id).filter {
                targetSelection.contains($0) || nodeIDs.contains($0)
            }
        }
        if !nodeIDs.isEmpty { try moveTargetNodes(nodeIDs, to: position, using: services.treeEditor) }
        let urls = items.compactMap(\.fileURL)
        guard !urls.isEmpty else { return }
        if creatingRules {
            try await addSourcesCreatingRules(urls, at: position, services: services)
        } else {
            try await addSources(urls, at: position, services: services)
        }
    }

    // MARK: - Rule suggestion

    /// Asks `RuleSuggesting` whether the file belongs to a family like `Enpass_2026-11-30.json`.
    func suggestRule(for url: URL, services: ServiceContainer) async {
        let parent = url.deletingLastPathComponent()
        let siblings: [FileItem]
        if TargetTreeLookup.pathKey(parent) == TargetTreeLookup.pathKey(sourceLocation) {
            siblings = sourceContents
        } else {
            siblings = (try? await services.fileSystem.contentsOfDirectory(at: parent, includeHidden: false)) ?? []
        }
        let key = TargetTreeLookup.pathKey(url)
        guard let file = siblings.first(where: { TargetTreeLookup.pathKey($0.url) == key }), !file.isDirectory else {
            ruleSuggestion = nil
            return
        }
        ruleSuggestion = services.ruleSuggester.suggestion(
            for: file, siblings: siblings.filter { $0.url != file.url }, home: services.paths.userHome)
    }

    /// Accepts the rule suggestion: the item from that folder is replaced by the rule, in one undo step.
    func acceptRuleSuggestion(using treeEditor: any TreeEditing, home: URL) throws(MacselectError) {
        guard let suggestion = ruleSuggestion, let tree = collection?.tree else { return }
        let folderKey = TargetTreeLookup.pathKey(suggestion.rule.source.resolvedURL(home: home))
        let candidates = TargetTreeLookup.allNodes(in: tree).filter { node in
            guard case .item(let item) = node else { return false }
            let parent = item.source.resolvedURL(home: home).deletingLastPathComponent()
            return TargetTreeLookup.pathKey(parent) == folderKey
        }
        let replaced = candidates.first { targetSelection.contains($0.id) } ?? candidates.last
        let rule = TreeNode.rule(RuleNode(label: suggestion.label, rule: suggestion.rule))
        var position = insertionPosition
        var newTree = tree
        if let replaced, let location = TargetTreeLookup.location(of: replaced.id, in: tree) {
            position = TreePosition(parent: location.parent, index: location.index)
            newTree = treeEditor.remove([replaced.id], from: tree)
        }
        newTree = try treeEditor.insert([rule], at: position, in: newTree)
        replaceTree(with: newTree, actionName: LocalizedStringResource("Create Rule", bundle: .macselectUI))
        ruleSuggestion = nil
        targetSelection = [rule.id]
    }

    /// Hides the rule suggestion.
    func dismissRuleSuggestion() {
        ruleSuggestion = nil
    }

    // MARK: - Reassign

    /// Starts "Reassign…" for an item or rule whose source is missing: the user picks the new place on the left.
    func beginReassigning(_ id: NodeID) {
        guard let node = targetNode(id) else { return }
        if case .folder = node { return }
        reassigningNodeID = id
        targetSelection = [id]
    }

    /// Ends "Reassign…" without a change.
    func cancelReassigning() {
        reassigningNodeID = nil
    }

    /// Points the node being reassigned at `url`. Items get a fresh bookmark, rules only the path (concept §7.4).
    func completeReassigning(with url: URL, services: ServiceContainer) async throws(MacselectError) {
        guard let id = reassigningNodeID, let node = targetNode(id), let collectionID = collection?.id else { return }
        var bookmark: Data?
        if case .item = node { bookmark = try? await services.bookmarks.makeBookmark(for: url) }
        guard collection?.id == collectionID else { return }
        let source = SourceRef(url: url, home: services.paths.userHome, bookmark: bookmark)
        reassigningNodeID = nil
        try applyTreeEdit(LocalizedStringResource("Reassign", bundle: .macselectUI)) { tree throws(MacselectError) in
            try services.treeEditor.replaceSource(of: id, with: source, in: tree)
        }
    }

    /// "Assign Selected": completes "Reassign…" with the single selected source item.
    func reassignToSourceSelection(services: ServiceContainer) async throws(MacselectError) {
        guard sourceSelection.count == 1, let url = sourceSelection.first else { return }
        try await completeReassigning(with: url, services: services)
    }

    // MARK: - Moved sources

    /// "Moved – accept?": stores the place the item's bookmark found it at as its new source, with a fresh
    /// bookmark, as one undo step (concept §7.4).
    func acceptMovedSource(of id: NodeID, at url: URL, services: ServiceContainer) async throws(MacselectError) {
        guard case .item = targetNode(id), let collectionID = collection?.id else { return }
        let bookmark = try? await services.bookmarks.makeBookmark(for: url)
        guard collection?.id == collectionID else { return }
        let source = SourceRef(url: url, home: services.paths.userHome, bookmark: bookmark)
        try applyTreeEdit(LocalizedStringResource("Accept New Location", bundle: .macselectUI)) {
            tree throws(MacselectError) in
            try services.treeEditor.replaceSource(of: id, with: source, in: tree)
        }
    }
}
