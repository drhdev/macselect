import Foundation
import MacselectModel
import MacselectPorts

/// Parsing and completion for "Go to Folder" (`⌘⇧G`), e.g. `~/Library/Application Su` → `Application Support`.
nonisolated enum SourcePathCompletion {
    /// The folder to list and the name prefix to complete.
    struct Query: Hashable, Sendable {
        var folder: URL
        var prefix: String
    }

    /// Most suggestions shown at once.
    static let limit = 12

    /// Expands typed text into an absolute URL: `~` is the home folder, relative paths start at `base`.
    /// Returns `nil` for empty input.
    static func expand(_ text: String, home: URL, base: URL) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let expanded = HomeDirectoryPath.expand(trimmed, home: SourcePath.key(home))
        if expanded.hasPrefix("/") { return SourcePath.folder(path: expanded) }
        return SourcePath.folder(path: SourcePath.key(base) + "/" + expanded)
    }

    /// Splits typed text into the folder to list and the prefix of the last component.
    static func query(for text: String, home: URL, base: URL) -> Query? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed == "~" { return Query(folder: SourcePath.folder(home), prefix: "") }
        // Split the raw text: standardizing first would swallow a lone "." that starts a hidden name.
        guard let slash = trimmed.lastIndex(of: "/") else {
            return Query(folder: SourcePath.folder(base), prefix: trimmed)
        }
        let prefix = String(trimmed[trimmed.index(after: slash)...])
        guard let folder = expand(String(trimmed[...slash]), home: home, base: base) else { return nil }
        return Query(folder: folder, prefix: prefix)
    }

    /// Folders in `items` whose name starts with `prefix`, ignoring case. Hidden folders only when the
    /// prefix starts with a dot. Packages are not offered, they open as files.
    static func completions(prefix: String, in items: [FileItem]) -> [URL] {
        let showsHidden = prefix.hasPrefix(".")
        return
            items
            .filter { $0.isDirectory && !$0.isPackage && (showsHidden || !$0.isHidden) }
            .filter { prefix.isEmpty || $0.name.lowercased().hasPrefix(prefix.lowercased()) }
            .prefix(limit)
            .map { SourcePath.folder($0.url) }
    }

    /// Text to put into the field for a chosen suggestion, abbreviated with `~` and ending with `/`
    /// so the next level is completed right away.
    static func text(for url: URL, home: URL) -> String {
        let path = SourcePath.display(url, home: home)
        return path.hasSuffix("/") ? path : path + "/"
    }
}
