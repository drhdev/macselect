import Foundation
import MacselectModel
import MacselectPorts
import os

private let logger = Logger(subsystem: "local.macselect", category: "SourceSearch")

/// Search of the source pane (work package D3, concept §6.0): finds entries by name in the visible folder
/// and its subfolders. The walk reads one folder at a time through `FileSystemReading`, stops at a fixed
/// number of matches and folders and ends as soon as the task is cancelled (CLAUDE.md 3a).
extension EditorModel {
    /// The most matches a search collects; the list says when it stopped there.
    static let sourceSearchResultLimit = 500
    /// The most folders a search reads, so a search in `/` or a huge tree ends in reasonable time.
    static let sourceSearchFolderLimit = 5_000
    /// Matches found since the last update of `sourceSearchResults`; fewer updates mean fewer redraws.
    private static let sourceSearchPublishBatch = 50

    /// The search text without surrounding white space; empty means no search.
    var trimmedSourceSearchText: String {
        sourceSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether the search results are shown in place of the folder contents.
    var isSourceSearchActive: Bool { !trimmedSourceSearchText.isEmpty }

    /// Whether the last search stopped at `sourceSearchResultLimit`.
    var isSourceSearchCapped: Bool { sourceSearchResults.count >= Self.sourceSearchResultLimit }

    /// Ends the search (Esc) and shows the folder contents again, with nothing selected.
    func clearSourceSearch() {
        sourceSearchText = ""
        sourceSearchResults = []
        sourceSelection = []
        isSearchingSource = false
    }

    /// Searches the visible folder and its subfolders for entries whose name contains the search text,
    /// ignoring case and diacritics like the Finder. Hidden entries are found only while they are shown.
    /// Packages and symbolic links are not descended into; unreadable folders are skipped.
    ///
    /// The caller debounces and cancels (the view's `task(id:)`). Results of a cancelled search, or of a
    /// search whose text or folder changed meanwhile, are dropped.
    func searchSource(using fileSystem: any FileSystemReading) async {
        let query = trimmedSourceSearchText
        let location = sourceLocation
        let includeHidden = showHiddenFiles
        guard !query.isEmpty else {
            if !sourceSearchResults.isEmpty { sourceSearchResults = [] }
            isSearchingSource = false
            return
        }
        isSearchingSource = true
        sourceSearchResults = []
        var isCurrent: Bool {
            !Task.isCancelled && query == trimmedSourceSearchText && location == sourceLocation
                && includeHidden == showHiddenFiles
        }
        var results: [FileItem] = []
        // Breadth first, so matches close to the visible folder come first.
        var pending = [location]
        var next = 0
        var unpublished = 0
        walk: while next < pending.count {
            let folder = pending[next]
            next += 1
            let items: [FileItem]
            do {
                items = try await fileSystem.contentsOfDirectory(at: folder, includeHidden: includeHidden)
            } catch {
                logger.debug("Search skips \(folder.path(percentEncoded: false), privacy: .private)")
                continue
            }
            guard isCurrent else { return }
            for item in items {
                if item.name.localizedStandardContains(query) {
                    results.append(item)
                    unpublished += 1
                    if results.count >= Self.sourceSearchResultLimit { break walk }
                }
                if item.isDirectory, !item.isPackage, !item.isSymbolicLink,
                    pending.count < Self.sourceSearchFolderLimit
                {
                    pending.append(item.url)
                }
            }
            if unpublished >= Self.sourceSearchPublishBatch {
                sourceSearchResults = results
                unpublished = 0
            }
        }
        guard isCurrent else { return }
        sourceSearchResults = results
        isSearchingSource = false
    }

    /// Shows a search result in its folder: opens the folder, selects the result and ends the search.
    func revealSearchResult(_ url: URL) {
        clearSourceSearch()
        revealInSource(url)
    }

    /// The folder of a search result relative to the searched folder, for the secondary line of a row.
    func searchResultFolder(of item: FileItem, home: URL) -> String {
        guard let parent = SourcePath.parent(of: item.url) else { return "" }
        let base = SourcePath.key(sourceLocation)
        let path = SourcePath.key(parent)
        if path == base { return SourcePath.name(of: parent, home: home) }
        if path.hasPrefix(base == "/" ? "/" : base + "/") {
            return String(path.dropFirst(base == "/" ? 1 : base.count + 1))
        }
        return SourcePath.display(parent, home: home)
    }
}
