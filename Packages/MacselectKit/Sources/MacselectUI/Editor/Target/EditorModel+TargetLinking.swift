import Foundation
import MacselectModel
import MacselectPorts
import os

/// Target pane behavior that connects it with the rest of the window: mutual highlighting with the source
/// pane, "Show in Source" (⌘←), saving the working copy and the debounced resolution.
extension EditorModel {
    private static let targetLogger = Logger(subsystem: "local.macselect", category: "Editor")

    // MARK: - Mutual highlighting

    /// Highlights on the left what the selected nodes back up: the item itself, the rule folder and the files
    /// a rule currently matches. Folders highlight everything inside them.
    func updateHighlightsForTargetSelection(home: URL) {
        var urls = Set<URL>()
        let selected = targetSelection.compactMap(targetNode)
        for node in selected.flatMap({ [$0] + TargetTreeLookup.allNodes(in: $0.children ?? []) }) {
            switch node {
            case .folder:
                continue
            case .item(let item):
                urls.insert(resolvedSourceURL(of: node.id) ?? item.source.resolvedURL(home: home))
            case .rule(let rule):
                urls.insert(rule.rule.source.resolvedURL(home: home))
                urls.formUnion(resolved?.entries.filter { $0.nodeID == node.id }.map(\.sourceURL) ?? [])
            }
        }
        if highlightedSourceURLs != urls { highlightedSourceURLs = urls }
    }

    /// Highlights on the right the nodes that back up what is selected on the left: items for the item itself
    /// or something inside it, rules for their folder or a file they match.
    func updateHighlightsForSourceSelection(home: URL) {
        let keys = Set(sourceSelection.map(TargetTreeLookup.pathKey))
        var ids = Set<NodeID>()
        if !keys.isEmpty {
            for node in TargetTreeLookup.allNodes(in: targetTree) {
                switch node {
                case .folder:
                    continue
                case .item(let item):
                    let itemKey = TargetTreeLookup.pathKey(item.source.resolvedURL(home: home))
                    if keys.contains(where: { $0 == itemKey || $0.hasPrefix(itemKey + "/") }) { ids.insert(node.id) }
                case .rule(let rule):
                    if keys.contains(TargetTreeLookup.pathKey(rule.rule.source.resolvedURL(home: home))) {
                        ids.insert(node.id)
                    }
                }
            }
            for entry in resolved?.entries ?? [] where keys.contains(TargetTreeLookup.pathKey(entry.sourceURL)) {
                ids.insert(entry.nodeID)
            }
        }
        if highlightedNodeIDs != ids { highlightedNodeIDs = ids }
    }

    // MARK: - Show in Source

    /// Whether "Show in Source" applies to the current selection.
    var canShowTargetSelectionInSource: Bool {
        guard let node = selectedTargetNode else { return false }
        if case .folder = node { return false }
        return true
    }

    /// "Show in Source" (⌘←): opens the source's folder on the left and selects it. For a rule, the rule
    /// folder is opened and its current matches are selected.
    func showTargetSelectionInSource(home: URL) {
        guard let node = selectedTargetNode else { return }
        let folder: URL
        let selection: Set<URL>
        switch node {
        case .folder:
            return
        case .item(let item):
            let url = resolvedSourceURL(of: node.id) ?? item.source.resolvedURL(home: home)
            folder = url.deletingLastPathComponent()
            selection = [url]
        case .rule(let rule):
            folder = rule.rule.source.resolvedURL(home: home)
            selection = Set(resolved?.entries.filter { $0.nodeID == node.id }.map(\.sourceURL) ?? [])
        }
        if TargetTreeLookup.pathKey(folder) != TargetTreeLookup.pathKey(sourceLocation) {
            sourceBackStack.append(sourceLocation)
            sourceForwardStack.removeAll()
            sourceLocation = folder
        }
        sourceSelection = selection
        highlightedSourceURLs = selection.isEmpty ? [folder] : selection
    }

    /// The URL the resolver found for an item (it may have moved, concept §7.4).
    private func resolvedSourceURL(of id: NodeID) -> URL? {
        resolved?.entries.first { $0.nodeID == id }?.sourceURL
    }

    // MARK: - Saving and resolving

    /// Resets the target pane state when another collection is opened and forgets its undo steps.
    func targetCollectionSelectionDidChange() {
        undoManager?.removeAllActions(withTarget: self)
        targetSelection = []
        renamingNodeID = nil
        reassigningNodeID = nil
        ruleSuggestion = nil
        highlightedNodeIDs = []
        highlightedSourceURLs = []
    }

    /// Call whenever `collection` changed. Copies a changed tree into the app model, saves it through
    /// `CollectionStoring` and resolves it again after `debounce`. A newer change cancels the pending
    /// resolution; saves run strictly in order.
    func collectionDidChange(
        appModel: AppModel, services: ServiceContainer, debounce: Duration = .milliseconds(300)
    ) {
        let previous = resolveTask
        previous?.cancel()
        guard let collection else {
            resolveTask = nil
            isResolving = false
            return
        }
        var toSave: BackupCollection?
        if let index = appModel.collections.firstIndex(where: { $0.id == collection.id }),
            appModel.collections[index].tree != collection.tree
        {
            appModel.collections[index].tree = collection.tree
            toSave = appModel.collections[index]
        }
        isResolving = true
        resolveTask = Task(priority: .userInitiated) { [weak self] in
            await previous?.value
            if let toSave {
                do throws(MacselectError) {
                    try await services.collections.save(toSave)
                } catch {
                    Self.targetLogger.error(
                        "Saving the collection failed: \(error.technicalDetail ?? "", privacy: .private)")
                    appModel.presentedError = error
                }
            }
            do {
                try await Task.sleep(for: debounce, tolerance: debounce / 5)
            } catch {
                return
            }
            await self?.resolve(collection, services: services, appModel: appModel)
        }
    }

    private func resolve(_ collection: BackupCollection, services: ServiceContainer, appModel: AppModel) async {
        do throws(MacselectError) {
            let result = try await services.resolver.resolve(collection)
            guard !Task.isCancelled, self.collection?.id == collection.id else { return }
            resolved = result
            isResolving = false
        } catch {
            guard !Task.isCancelled else { return }
            isResolving = false
            if case .cancelled = error { return }
            Self.targetLogger.error(
                "Resolving the collection failed: \(error.technicalDetail ?? "", privacy: .private)")
            appModel.presentedError = error
        }
    }
}
