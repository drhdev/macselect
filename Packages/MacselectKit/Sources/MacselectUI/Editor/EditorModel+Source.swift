import Foundation
import MacselectModel
import MacselectPorts
import os

private let logger = Logger(subsystem: "local.macselect", category: "SourceBrowser")

/// Behavior of the source pane (work package B4): a strictly read-only mini Finder.
/// Uses only the stored state of `EditorModel` (decision E11) and reads through `FileSystemReading`.
extension EditorModel {
    // MARK: Navigation

    /// Whether there is a folder to go back to.
    var canGoBackInSource: Bool { !sourceBackStack.isEmpty }

    /// Whether there is a folder to go forward to.
    var canGoForwardInSource: Bool { !sourceForwardStack.isEmpty }

    /// Opens `url` in the active tab and records the previous folder in the history.
    /// - Parameters:
    ///   - url: the folder to open.
    ///   - selecting: entries to select once the folder is shown.
    func navigateSource(to url: URL, selecting: Set<URL> = []) {
        let target = SourcePath.folder(url)
        guard SourcePath.key(target) != SourcePath.key(sourceLocation) else {
            if !selecting.isEmpty { sourceSelection = selecting }
            return
        }
        sourceBackStack.append(sourceLocation)
        sourceForwardStack.removeAll()
        show(target, selecting: selecting)
    }

    /// Goes back one folder in the history.
    func goBackInSource() {
        guard let previous = sourceBackStack.popLast() else { return }
        sourceForwardStack.append(sourceLocation)
        show(previous, selecting: [])
    }

    /// Goes forward one folder in the history.
    func goForwardInSource() {
        guard let next = sourceForwardStack.popLast() else { return }
        sourceBackStack.append(sourceLocation)
        show(next, selecting: [])
    }

    /// Opens the enclosing folder and selects the folder that was open.
    func goToEnclosingSourceFolder() {
        guard let parent = SourcePath.parent(of: sourceLocation) else { return }
        navigateSource(to: parent, selecting: [sourceLocation])
    }

    /// Opens a folder; files and packages are not opened (the source stays read-only, Quick Look previews them).
    func openSourceItem(_ item: FileItem) {
        guard item.isDirectory, !item.isPackage else { return }
        navigateSource(to: item.url)
    }

    /// Primary action (Return, double click) on `urls`: opens a single folder.
    /// - Returns: the file to show in Quick Look when a single file or package was activated.
    func activateSourceItems(_ urls: Set<URL>) -> URL? {
        guard urls.count == 1, let url = urls.first, let item = sourceContents.first(where: { $0.url == url }) else {
            return nil
        }
        if item.isDirectory && !item.isPackage {
            openSourceItem(item)
            return nil
        }
        return url
    }

    /// Opens the selected folder, if exactly one is selected.
    func openSelectedSourceItem() {
        guard let item = selectedSourceItems.first, selectedSourceItems.count == 1 else { return }
        openSourceItem(item)
    }

    /// The selected entries of the visible folder, in display order.
    var selectedSourceItems: [FileItem] {
        sourceContents.filter { sourceSelection.contains($0.url) }
    }

    /// Folders from the root down to the visible folder, for the path bar.
    var sourcePathComponents: [URL] { SourcePath.components(of: sourceLocation) }

    /// Recently visited folders, newest first, without duplicates and without `excluded` folders.
    func recentSourceLocations(limit: Int = 5, excluding excluded: [URL] = []) -> [URL] {
        var seen = Set(excluded.map(SourcePath.key))
        seen.insert(SourcePath.key(sourceLocation))
        var result: [URL] = []
        for url in sourceBackStack.reversed() where result.count < limit {
            if seen.insert(SourcePath.key(url)).inserted { result.append(url) }
        }
        return result
    }

    /// Shows a folder without touching the history.
    private func show(_ url: URL, selecting: Set<URL>) {
        sourceLocation = url
        sourceContents = []
        sourceError = nil
        sourceSelection = selecting
    }

    // MARK: Collection's last location

    /// Opens the folder the collection showed last, starting a fresh history. Keeps the current folder
    /// when the collection remembers none.
    func restoreSourceLocation(home: URL) {
        guard let reference = collection?.lastSourceLocation else { return }
        let url = SourcePath.folder(reference.resolvedURL(home: home))
        guard url != sourceLocation else { return }
        sourceBackStack.removeAll()
        sourceForwardStack.removeAll()
        show(url, selecting: [])
    }

    /// Stores the visible folder in the working copy of the collection, so the editor reopens there.
    func rememberSourceLocation(home: URL) {
        guard collection != nil else { return }
        let reference = SourceRef(path: SourcePath.display(sourceLocation, home: home))
        guard collection?.lastSourceLocation?.path != reference.path else { return }
        collection?.lastSourceLocation = reference
    }

    // MARK: Tabs

    /// All tabs in display order: the active folder first, then the additional tabs.
    var sourceTabLocations: [URL] { [sourceLocation] + sourceTabs }

    /// Opens a new tab and makes it active, like `⌘T` in the Finder.
    /// - Parameter url: folder for the new tab; `nil` opens the visible folder again.
    func openSourceTab(showing url: URL? = nil) {
        sourceTabs.insert(sourceLocation, at: 0)
        guard let url else { return }
        let target = SourcePath.folder(url)
        guard SourcePath.key(target) != SourcePath.key(sourceLocation) else { return }
        sourceBackStack.removeAll()
        sourceForwardStack.removeAll()
        show(target, selecting: [])
    }

    /// Activates the additional tab at `index`; the previously active folder takes its place.
    /// The history belongs to the tab that was active and is cleared.
    func selectSourceTab(at index: Int) {
        guard sourceTabs.indices.contains(index) else { return }
        let target = sourceTabs[index]
        sourceTabs[index] = sourceLocation
        sourceBackStack.removeAll()
        sourceForwardStack.removeAll()
        if target != sourceLocation { show(target, selecting: []) }
    }

    /// Closes the additional tab at `index`.
    func closeSourceTab(at index: Int) {
        guard sourceTabs.indices.contains(index) else { return }
        sourceTabs.remove(at: index)
    }

    /// Closes the active tab and activates the next one. Does nothing when only one tab is open.
    func closeActiveSourceTab() {
        guard !sourceTabs.isEmpty else { return }
        let next = sourceTabs.removeFirst()
        sourceBackStack.removeAll()
        sourceForwardStack.removeAll()
        if next != sourceLocation { show(next, selecting: []) }
    }

    // MARK: Loading

    /// Loads the visible folder (only this one, CLAUDE.md 3a). Results arriving after the task was
    /// cancelled or the folder changed are dropped.
    func loadSourceContents(using fileSystem: any FileSystemReading) async {
        let location = sourceLocation
        let includeHidden = showHiddenFiles
        do {
            let items = try await fileSystem.contentsOfDirectory(at: location, includeHidden: includeHidden)
            guard !Task.isCancelled, location == sourceLocation, includeHidden == showHiddenFiles else { return }
            sourceContents = items
            sourceError = nil
            // Selections may come without the trailing slash of folder URLs; match them by path.
            let selectedKeys = Set(sourceSelection.map(SourcePath.key))
            let selected = Set(items.filter { selectedKeys.contains(SourcePath.key($0.url)) }.map(\.url))
            if selected != sourceSelection { sourceSelection = selected }
        } catch {
            guard !Task.isCancelled, location == sourceLocation else { return }
            logger.error("Could not list folder \(location.path(percentEncoded: false), privacy: .private)")
            sourceContents = []
            sourceError = error
        }
    }

    /// Shows or hides hidden files (`⌘⇧.`); the folder is reloaded by the view.
    func toggleHiddenFiles() {
        showHiddenFiles.toggle()
    }

    // MARK: Go to Folder

    /// Folder suggestions for the text typed into "Go to Folder".
    func folderCompletions(
        for text: String, home: URL, using fileSystem: any FileSystemReading
    ) async -> [URL] {
        guard let query = SourcePathCompletion.query(for: text, home: home, base: sourceLocation) else { return [] }
        do {
            let items = try await fileSystem.contentsOfDirectory(at: query.folder, includeHidden: true)
            return SourcePathCompletion.completions(prefix: query.prefix, in: items)
        } catch {
            return []
        }
    }

    /// Opens the typed folder. For a file, opens its folder and selects it, like the Finder.
    /// - Throws: `sourceMissing` when nothing exists at the path, or the error of reading it.
    func goToFolder(_ text: String, home: URL, using fileSystem: any FileSystemReading) async throws(MacselectError) {
        guard let url = SourcePathCompletion.expand(text, home: home, base: sourceLocation) else {
            throw .sourceMissing(path: text)
        }
        let item = try await fileSystem.item(at: url)
        if item.isDirectory && !item.isPackage {
            navigateSource(to: item.url)
        } else if let parent = SourcePath.parent(of: url) {
            navigateSource(to: parent, selecting: [item.url])
        }
        isGoToFolderPresented = false
    }

    // MARK: Filter

    /// Entries of the visible folder that the filter highlights.
    func sourceFilterMatches(_ filter: SourceFilter, now: Date) -> Set<URL> {
        Set(filter.matches(in: sourceContents, now: now).map(\.url))
    }

    /// Whether "Turn Filter into Rule →" has something to work with.
    func canTurnIntoRule(_ filter: SourceFilter) -> Bool {
        filter.isActive || selectedSourceItems.contains { !$0.isDirectory || $0.isPackage }
    }

    /// Turns the filter into a rule for the visible folder and offers it as `ruleSuggestion`, which the
    /// target pane places into the tree. Without a filter, asks `RuleSuggesting` about the selected file.
    func turnFilterIntoRule(_ filter: SourceFilter, home: URL, now: Date, suggester: any RuleSuggesting) {
        if let pattern = filter.pattern {
            let folder = SourcePath.name(of: sourceLocation, home: home)
            let rule = Rule(
                source: SourceRef(path: SourcePath.display(sourceLocation, home: home)), patterns: [pattern],
                selection: filter.selection)
            let label = String(localized: LocalizedStringResource("\(pattern) in \(folder)", bundle: .macselectUI))
            ruleSuggestion = RuleSuggestion(
                label: label, rule: rule, matchCount: filter.matches(in: sourceContents, now: now).count)
            return
        }
        guard let file = selectedSourceItems.first(where: { !$0.isDirectory || $0.isPackage }) else { return }
        let siblings = sourceContents.filter { $0.url != file.url }
        ruleSuggestion = suggester.suggestion(for: file, siblings: siblings, home: home)
    }

    // MARK: Links to the target pane

    /// Shows `url` in the source: opens its folder, selects and highlights it (`⌘←` "Show in Source").
    func revealInSource(_ url: URL) {
        if let parent = SourcePath.parent(of: url) {
            navigateSource(to: parent, selecting: [url])
        }
        highlightedSourceURLs = [url]
    }

    /// Whether the target pane asked to highlight `url`; compared by path, as URLs may differ in the slash.
    func isHighlightedInSource(_ url: URL) -> Bool {
        guard !highlightedSourceURLs.isEmpty else { return false }
        let key = SourcePath.key(url)
        return highlightedSourceURLs.contains { SourcePath.key($0) == key }
    }

    /// Highlights the target nodes of the selected source entries, so the right side shows where they land.
    func highlightNodesForSourceSelection(home: URL) {
        let keys = Set(sourceSelection.map(SourcePath.key))
        var ids: Set<NodeID> = []
        for entry in resolved?.entries ?? [] where keys.contains(SourcePath.key(entry.sourceURL)) {
            ids.insert(entry.nodeID)
        }
        Self.collectNodes(collection?.tree ?? [], matching: keys, home: home, into: &ids)
        if ids != highlightedNodeIDs { highlightedNodeIDs = ids }
    }

    /// Markers for the visible folder, recomputed when the tree or resolution changes.
    func sourceMarks(home: URL) -> SourceMarks {
        SourceMarks(tree: collection?.tree ?? [], resolved: resolved, home: home)
    }

    private static func collectNodes(
        _ nodes: [TreeNode], matching keys: Set<String>, home: URL, into ids: inout Set<NodeID>
    ) {
        for node in nodes {
            switch node {
            case .folder(let folder):
                collectNodes(folder.children, matching: keys, home: home, into: &ids)
            case .item(let item):
                if keys.contains(SourcePath.key(item.source.resolvedURL(home: home))) { ids.insert(item.id) }
            case .rule(let rule):
                if keys.contains(SourcePath.key(rule.rule.source.resolvedURL(home: home))) { ids.insert(rule.id) }
            }
        }
    }
}
