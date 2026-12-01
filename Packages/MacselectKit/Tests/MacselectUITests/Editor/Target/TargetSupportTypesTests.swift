import Foundation
import MacselectModel
import MacselectTestSupport
import Testing

@testable import MacselectUI

@Suite("Target tree helpers: lookup, drop items, node index")
struct TargetSupportTypesTests {
    private let tree = SampleCollections.dotfiles.tree

    @Test func locationFindsParentAndIndex() throws {
        let folder = try #require(tree.first)
        let child = try #require(folder.children?.last)
        #expect(TargetTreeLookup.location(of: child.id, in: tree) == .init(parent: folder.id, index: 1))
        #expect(TargetTreeLookup.location(of: folder.id, in: tree) == .init(parent: nil, index: 0))
        #expect(TargetTreeLookup.location(of: NodeID(), in: tree) == nil)
        #expect(TargetTreeLookup.allNodes(in: tree).count == 4)
    }

    @Test func uniqueNameCountsUpCaseInsensitively() {
        let siblings: [TreeNode] = [
            .folder(FolderNode(name: "new folder")), .folder(FolderNode(name: "New Folder 2")),
        ]
        #expect(TargetTreeLookup.uniqueName("New Folder", among: siblings) == "New Folder 3")
        #expect(TargetTreeLookup.uniqueName("Other", among: siblings) == "Other")
    }

    @Test func pathKeyDropsTrailingSlash() {
        #expect(TargetTreeLookup.pathKey(URL(filePath: "/Users/a/b/", directoryHint: .isDirectory)) == "/Users/a/b")
        #expect(TargetTreeLookup.pathKey(URL(filePath: "/")) == "/")
    }

    @Test func dropItemTokenRoundTrip() throws {
        let item = TargetDropItem.node(NodeID())
        #expect(try TargetDropItem(token: item.token) == item)
        #expect(throws: TargetDropItem.TransferError.self) { try TargetDropItem(token: "hello") }
        let file = URL(filePath: "/Users/a/Notes.txt")
        #expect(try TargetDropItem(url: file) == .file(file))
    }

    @Test func nodeIndexSumsEntriesPerNodeAndOverall() throws {
        let folder = try #require(tree.first)
        let zshrc = try #require(folder.children?.first)
        let ssh = try #require(tree.last)
        let entries = [
            ResolvedEntry(
                nodeID: zshrc.id, sourceURL: URL(filePath: "/Users/a/.zshrc"), targetPath: "Shell/.zshrc",
                isDirectory: false, size: 100, modificationDate: nil, status: .ok),
            ResolvedEntry(
                nodeID: ssh.id, sourceURL: URL(filePath: "/Users/a/.ssh"), targetPath: ".ssh",
                isDirectory: true, size: 0, modificationDate: nil, status: .ok),
            ResolvedEntry(
                nodeID: ssh.id, sourceURL: URL(filePath: "/Users/a/.ssh/config"), targetPath: ".ssh/config",
                isDirectory: false, size: 50, modificationDate: nil, status: .ok),
        ]
        let resolved = ResolvedCollection(
            collectionID: SampleCollections.dotfiles.id, resolvedAt: .now, entries: entries)
        let index = TargetNodeIndex(resolved: resolved)
        #expect(index.isResolved)
        #expect(index.fileCount == 2)
        #expect(index.totalBytes == 150)
        #expect(index[ssh.id].isDirectory)
        #expect(index[ssh.id].totalBytes == 50)
        #expect(index[NodeID()] == .empty)
    }

    @Test func movedItemOffersItsNewPlaceEvenUnderAMoreSevereStatus() throws {
        let ssh = try #require(SampleCollections.dotfiles.tree.last)
        let newURL = URL(filePath: "/Users/a/Archive/.ssh")
        let entries = [
            ResolvedEntry(
                nodeID: ssh.id, sourceURL: newURL, targetPath: ".ssh", isDirectory: true, size: 0,
                modificationDate: nil, status: .moved),
            ResolvedEntry(
                nodeID: ssh.id, sourceURL: newURL.appending(path: "id"), targetPath: ".ssh/id", isDirectory: false,
                size: 5, modificationDate: nil, status: .noAccess),
        ]
        let issues = [
            NodeIssue(nodeID: ssh.id, status: .moved, path: "~/Archive/.ssh"),
            NodeIssue(nodeID: ssh.id, status: .noAccess, path: "~/Archive/.ssh/id"),
        ]
        let resolved = ResolvedCollection(
            collectionID: SampleCollections.dotfiles.id, resolvedAt: .now, entries: entries, issues: issues)
        let index = TargetNodeIndex(resolved: resolved)
        #expect(index[ssh.id].status == .noAccess)
        #expect(index[ssh.id].movedPath == "~/Archive/.ssh")
        #expect(index[ssh.id].acceptableMove == newURL)
        #expect(index.warningCount == 1)
        #expect(TargetNodeIndex(resolved: nil)[ssh.id].acceptableMove == nil)
    }

    @Test func emptyIndexIsNotResolved() {
        let index = TargetNodeIndex(resolved: nil)
        #expect(!index.isResolved)
        #expect(index.fileCount == 0)
    }
}
