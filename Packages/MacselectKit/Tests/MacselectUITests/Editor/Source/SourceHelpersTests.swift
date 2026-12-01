import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@Suite("Source markers, paths and completion")
struct SourceHelpersTests {
    let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)

    // MARK: Markers

    @Test func markersForItemsFoldersAndRules() {
        let tree = SampleCollections.dotfiles.tree + SampleCollections.enpass.tree
        let marks = SourceMarks(tree: tree, resolved: nil, home: home)
        #expect(marks.mark(for: URL(filePath: "/Users/test/.zshrc")) == .included)
        #expect(marks.mark(for: URL(filePath: "/Users/test/.ssh/", directoryHint: .isDirectory)) == .included)
        #expect(marks.mark(for: URL(filePath: "/Users/test/.ssh/config")) == .included)
        #expect(marks.mark(for: URL(filePath: "/Users/test")) == .containsIncluded)
        #expect(marks.mark(for: URL(filePath: "/Users/test/Documents/Enpass/Backups")) == .containsIncluded)
        #expect(marks.mark(for: URL(filePath: "/Users/test/Desktop")) == .none)
        #expect(marks.mark(for: URL(filePath: "/Users")) == .containsIncluded)
    }

    @Test func markersIncludeResolvedMatchesButNotExcludedOnes() {
        let match = URL(filePath: "/Users/test/Documents/Enpass/Backups/a.enpassbackup")
        let missing = URL(filePath: "/Users/test/Elsewhere/b.txt")
        let resolved = ResolvedCollection(
            collectionID: CollectionID(), resolvedAt: .now,
            entries: [
                ResolvedEntry(
                    nodeID: NodeID(), sourceURL: match, targetPath: "a", isDirectory: false, size: 1,
                    modificationDate: nil, status: .ok),
                ResolvedEntry(
                    nodeID: NodeID(), sourceURL: missing, targetPath: "b", isDirectory: false, size: 1,
                    modificationDate: nil, status: .missing),
            ])
        let marks = SourceMarks(tree: [], resolved: resolved, home: home)
        #expect(marks.mark(for: match) == .included)
        #expect(marks.mark(for: missing) == .none)
        #expect(marks.mark(for: URL(filePath: "/Users/test/Elsewhere")) == .none)
    }

    @Test func emptyMarksMarkNothing() {
        #expect(SourceMarks().mark(for: URL(filePath: "/")) == .none)
    }

    // MARK: Paths

    @Test func pathKeysIgnoreTrailingSlashes() {
        #expect(SourcePath.key(URL(filePath: "/a/b/", directoryHint: .isDirectory)) == "/a/b")
        #expect(SourcePath.key(URL(filePath: "/")) == "/")
        #expect(SourcePath.folder(URL(filePath: "/a/b")) == SourcePath.folder(path: "/a/b/"))
        #expect(SourcePath.normalize("/a/./c/../b") == "/a/b")
    }

    @Test func parentsAndAncestors() {
        #expect(SourcePath.parent(of: URL(filePath: "/")) == nil)
        #expect(SourcePath.parent(of: URL(filePath: "/a")).map(SourcePath.key) == "/")
        #expect(SourcePath.ancestorKeys(of: "/a/b/c") == ["/a/b", "/a", "/"])
        #expect(SourcePath.ancestorKeys(of: "/").isEmpty)
    }

    @Test func displayNamesUseTheTilde() {
        #expect(SourcePath.display(URL(filePath: "/Users/test/.ssh"), home: home) == "~/.ssh")
        #expect(SourcePath.display(URL(filePath: "/etc"), home: home) == "/etc")
        #expect(SourcePath.name(of: home, home: home) == "~")
        #expect(SourcePath.name(of: URL(filePath: "/"), home: home) == "/")
        #expect(SourcePath.name(of: URL(filePath: "/Users/test/Library"), home: home) == "Library")
    }

    @Test func favoritesStartAtHome() {
        let favorites = SourceFavorite.defaults(home: home)
        #expect(favorites.first.map { SourcePath.key($0.url) } == "/Users/test")
        #expect(favorites.contains { SourcePath.key($0.url) == "/Users/test/.ssh" })
        #expect(favorites.contains { SourcePath.key($0.url) == "/Volumes" })
        #expect(Set(favorites.map(\.id)).count == favorites.count)
    }

    // MARK: Completion

    @Test func expandingTypedPaths() {
        let base = SourcePath.folder(path: "/Users/test/Documents")
        #expect(SourcePathCompletion.expand("~", home: home, base: base).map(SourcePath.key) == "/Users/test")
        let library = SourcePathCompletion.expand("~/Library", home: home, base: base)
        #expect(library.map(SourcePath.key) == "/Users/test/Library")
        #expect(SourcePathCompletion.expand("/etc/", home: home, base: base).map(SourcePath.key) == "/etc")
        let relative = SourcePathCompletion.expand("Enpass", home: home, base: base)
        #expect(relative.map(SourcePath.key) == "/Users/test/Documents/Enpass")
        #expect(SourcePathCompletion.expand("  ", home: home, base: base) == nil)
    }

    @Test func queriesSplitFolderAndPrefix() {
        let base = SourcePath.folder(path: "/")
        let query = SourcePathCompletion.query(for: "~/Library/App", home: home, base: base)
        #expect(query.map { SourcePath.key($0.folder) } == "/Users/test/Library")
        #expect(query?.prefix == "App")
        let slash = SourcePathCompletion.query(for: "~/Library/", home: home, base: base)
        #expect(slash?.prefix == "")
        #expect(SourcePathCompletion.query(for: "~", home: home, base: base)?.prefix == "")
        #expect(SourcePathCompletion.query(for: "/", home: home, base: base).map { SourcePath.key($0.folder) } == "/")
        #expect(SourcePathCompletion.query(for: "", home: home, base: base) == nil)
    }

    @Test func completionsSkipFilesPackagesAndAreLimited() {
        let parent = SourcePath.folder(path: "/x")
        var items = (0..<20).map {
            FileItem(url: parent.appending(path: "Folder\($0)"), name: "Folder\($0)", isDirectory: true, size: 0)
        }
        items.append(
            FileItem(url: parent.appending(path: "Folder.txt"), name: "Folder.txt", isDirectory: false, size: 1))
        items.append(
            FileItem(
                url: parent.appending(path: "Folder.app"), name: "Folder.app", isDirectory: true, isPackage: true,
                size: 1))
        let completions = SourcePathCompletion.completions(prefix: "folder", in: items)
        #expect(completions.count == SourcePathCompletion.limit)
        #expect(!completions.contains { $0.lastPathComponent.contains(".") })
    }

    @Test func completionTextEndsWithSlash() {
        #expect(SourcePathCompletion.text(for: URL(filePath: "/Users/test/Library"), home: home) == "~/Library/")
        #expect(SourcePathCompletion.text(for: URL(filePath: "/"), home: home) == "/")
    }
}
