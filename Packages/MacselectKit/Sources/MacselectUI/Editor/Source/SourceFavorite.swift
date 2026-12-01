import Foundation

/// A fixed location in the source browser's favorites (concept §6.0): Home, Library, dotfiles, Volumes.
nonisolated struct SourceFavorite: Sendable, Identifiable {
    var id: String { SourcePath.key(url) }
    var title: LocalizedStringResource
    var symbolName: String
    var url: URL

    /// The default favorites for a home folder.
    static func defaults(home: URL) -> [SourceFavorite] {
        let home = SourcePath.folder(home)
        return [
            SourceFavorite(
                title: LocalizedStringResource("Home", bundle: .macselectUI), symbolName: "house", url: home),
            SourceFavorite(
                title: LocalizedStringResource("Documents", bundle: .macselectUI), symbolName: "doc",
                url: SourcePath.folder(home.appending(path: "Documents"))),
            SourceFavorite(
                title: LocalizedStringResource("Library", bundle: .macselectUI), symbolName: "building.columns",
                url: SourcePath.folder(home.appending(path: "Library"))),
            SourceFavorite(
                title: LocalizedStringResource("Application Support", bundle: .macselectUI),
                symbolName: "shippingbox",
                url: SourcePath.folder(home.appending(path: "Library/Application Support"))),
            SourceFavorite(
                title: LocalizedStringResource("SSH Keys", bundle: .macselectUI), symbolName: "key",
                url: SourcePath.folder(home.appending(path: ".ssh"))),
            SourceFavorite(
                title: LocalizedStringResource("Configuration", bundle: .macselectUI), symbolName: "gearshape",
                url: SourcePath.folder(home.appending(path: ".config"))),
            SourceFavorite(
                title: LocalizedStringResource("Volumes", bundle: .macselectUI), symbolName: "externaldrive",
                url: SourcePath.folder(path: "/Volumes")),
        ]
    }
}
