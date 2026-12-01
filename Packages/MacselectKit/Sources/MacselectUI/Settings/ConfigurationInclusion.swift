import Foundation
import MacselectModel
import MacselectPorts

/// What "Include macselect's Configuration…" adds to a collection (concept §12.1): the collection files and
/// `settings.json`, nothing else. History, damaged copies, temporary images, mounts and locks stay out, and
/// passwords live in the keychain, never in these files.
nonisolated enum ConfigurationInclusion {
    /// Name of the folder in the image that holds the configuration.
    static var folderName: String {
        String(localized: LocalizedStringResource("macselect Configuration", bundle: .macselectUI))
    }

    /// Leftovers that may appear next to the collection files and are never worth backing up.
    static let excludedPatterns: [ExcludePattern] = [".DS_Store", "*.tmp", "*.lock", "*.partial", ".*.swp"]

    /// The configuration's files and folders, all from `AppPaths`.
    static func configurationURLs(paths: AppPaths) -> [URL] {
        [paths.collectionsDirectory, paths.settingsFile]
    }

    /// The new tree with the configuration entries added.
    ///
    /// The entries go into the folder `folderName` at the image root; an existing root folder of that name is
    /// reused.
    /// - Parameters:
    ///   - urls: the configuration entries that are not in the collection yet.
    ///   - tree: the collection's current tree.
    ///   - home: the user's home, to abbreviate paths with `~`.
    ///   - bookmarks: bookmarks per URL, if they could be made.
    ///   - treeEditor: the tree facade.
    /// - Returns: the changed tree.
    /// - Throws: the tree facade's error when the entries cannot be inserted.
    static func tree(
        adding urls: [URL], to tree: [TreeNode], home: URL, bookmarks: [URL: Data], treeEditor: any TreeEditing
    ) throws(MacselectError) -> [TreeNode] {
        let items = urls.map { url in
            TreeNode.item(
                ItemNode(
                    source: SourceRef(url: url, home: home, bookmark: bookmarks[url]),
                    exclude: url.hasDirectoryPath ? excludedPatterns : []))
        }
        let name = folderName
        let existingFolder = tree.first { node in
            if case .folder(let folder) = node { return folder.name == name }
            return false
        }
        if let existingFolder {
            return try treeEditor.insert(items, at: TreePosition(parent: existingFolder.id), in: tree)
        }
        return try treeEditor.insert([.folder(FolderNode(name: name, children: items))], at: .root, in: tree)
    }
}
