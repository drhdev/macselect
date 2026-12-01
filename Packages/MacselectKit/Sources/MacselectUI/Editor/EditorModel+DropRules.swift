import Foundation
import MacselectModel
import MacselectPorts

/// Work package D3: ⌥-drag of a folder creates a rule (concept §6.0, filter bar) and the one-time notice for
/// dropped files that only root can read (concept §12.5).
extension EditorModel {
    // MARK: - ⌥-drag creates rules

    /// The rule a folder dragged with ⌥ turns into: the active filter of the filter bar applied to that
    /// folder, or without a filter "the newest file" in it. The user refines it in the inspector.
    /// - Parameters:
    ///   - folder: the dragged folder.
    ///   - home: the home folder, written as `~` into the rule's source.
    /// - Returns: the rule node, not yet in the tree.
    func folderRule(for folder: URL, home: URL) -> RuleNode {
        let source = SourceRef(path: SourcePath.display(folder, home: home))
        let name = SourcePath.name(of: folder, home: home)
        if let pattern = sourceFilter.pattern {
            let label = String(localized: LocalizedStringResource("\(pattern) in \(name)", bundle: .macselectUI))
            return RuleNode(
                label: label, rule: Rule(source: source, patterns: [pattern], selection: sourceFilter.selection))
        }
        let label = String(localized: LocalizedStringResource("Newest file in \(name)", bundle: .macselectUI))
        return RuleNode(label: label, rule: Rule(source: source, patterns: ["*"], selection: .newest(1)))
    }

    /// Adds dragged URLs at `position`, turning folders into rules (`folderRule(for:home:)`) and adding
    /// files and packages as items, all in one undo step. Selects the new nodes.
    func addSourcesCreatingRules(_ urls: [URL], at position: TreePosition, services: ServiceContainer)
        async throws(MacselectError)
    {
        guard let collectionID = collection?.id, !urls.isEmpty else { return }
        let home = services.paths.userHome
        var nodes: [TreeNode] = []
        var ruleCount = 0
        for url in urls {
            let item = await sourceItem(at: url, using: services.fileSystem)
            if let item, item.isDirectory, !item.isPackage {
                nodes.append(.rule(folderRule(for: item.url, home: home)))
                ruleCount += 1
            } else {
                let bookmark = try? await services.bookmarks.makeBookmark(for: url)
                nodes.append(.item(ItemNode(source: SourceRef(url: url, home: home, bookmark: bookmark))))
            }
        }
        guard collection?.id == collectionID else { return }
        let actionName =
            ruleCount > 1
            ? LocalizedStringResource("Create Rules", bundle: .macselectUI)
            : LocalizedStringResource("Create Rule", bundle: .macselectUI)
        try applyTreeEdit(actionName) { tree throws(MacselectError) in
            try services.treeEditor.insert(nodes, at: position, in: tree)
        }
        if let parent = position.parent { expandedFolderIDs.insert(parent) }
        targetSelection = Set(nodes.map(\.id))
        ruleSuggestion = nil
        await noteRootFiles(among: urls, using: services.fileSystem)
    }

    // MARK: - Root files

    /// Shows the administrator notice for those of `urls` that only root can read (concept §12.5), once per
    /// drop: each drop with such files replaces the notice, a drop without them leaves it alone.
    ///
    /// `PrivilegedFileReading` cannot tell which files the helper's allowlist already holds, so the notice
    /// appears for every root file that is added; approving is idempotent in Settings → Privileges.
    func noteRootFiles(among urls: [URL], using fileSystem: any FileSystemReading) async {
        var rootFiles: [URL] = []
        for url in urls {
            if let item = await sourceItem(at: url, using: fileSystem), item.access == .needsRoot {
                rootFiles.append(item.url)
            }
        }
        guard !rootFiles.isEmpty else { return }
        unapprovedRootFiles = rootFiles
    }

    /// Hides the administrator notice.
    func dismissRootFileNotice() {
        unapprovedRootFiles = nil
    }

    /// Metadata of a dragged URL: from the visible folder or the search results when it is there, otherwise
    /// read through `FileSystemReading`. `nil` when it cannot be read.
    func sourceItem(at url: URL, using fileSystem: any FileSystemReading) async -> FileItem? {
        let key = SourcePath.key(url)
        let matches: (FileItem) -> Bool = { SourcePath.key($0.url) == key }
        if let known = sourceContents.first(where: matches) ?? sourceSearchResults.first(where: matches) {
            return known
        }
        return try? await fileSystem.item(at: url)
    }
}
