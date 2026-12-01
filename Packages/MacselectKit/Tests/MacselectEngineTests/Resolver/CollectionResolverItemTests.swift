import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("CollectionResolver – fixed items")
struct CollectionResolverItemTests {
    let fixture = ResolverFixture()

    @Test func fixedFileInFolder() async throws {
        await fixture.fileSystem.addFile("/Users/test/.zshrc", size: 120)
        let result = try await fixture.resolve([ResolverFixture.folder("Shell", [ResolverFixture.item("~/.zshrc")])])
        #expect(result.targetPaths == ["Shell/.zshrc"])
        let entry = try #require(result.entry("Shell/.zshrc"))
        #expect(entry.status == .ok)
        #expect(entry.size == 120)
        #expect(!entry.isDirectory)
        #expect(entry.sourceURL.path(percentEncoded: false) == "/Users/test/.zshrc")
        #expect(result.fileCount == 1)
        #expect(result.totalBytes == 120)
        #expect(result.issues.isEmpty)
    }

    @Test func renameChangesTargetName() async throws {
        await fixture.fileSystem.addFile("/Users/test/.ssh/config", size: 10)
        let result = try await fixture.resolve([ResolverFixture.item("~/.ssh/config", rename: "ssh-config")])
        #expect(result.targetPaths == ["ssh-config"])
    }

    @Test func folderIsRecursiveAndSkipsExcludedNames() async throws {
        await fixture.fileSystem.addFile("/Users/test/.ssh/id_ed25519", size: 400)
        await fixture.fileSystem.addFile("/Users/test/.ssh/keys/work.pub", size: 100)
        await fixture.fileSystem.addFile("/Users/test/.ssh/agent.sock", size: 1)
        await fixture.fileSystem.addFile("/Users/test/.ssh/cache/node_modules/x.js", size: 5)
        let result = try await fixture.resolve([
            ResolverFixture.item("~/.ssh", exclude: ["*.sock", "node_modules"])
        ])
        #expect(
            result.targetPaths == [".ssh", ".ssh/cache", ".ssh/id_ed25519", ".ssh/keys", ".ssh/keys/work.pub"])
        #expect(result.fileCount == 2)
        #expect(result.totalBytes == 500)
        #expect(result.entry(".ssh")?.isDirectory == true)
        #expect(result.entry(".ssh")?.size == 0)
    }

    @Test func missingFileIsReportedButNotIncluded() async throws {
        let node = ResolverFixture.item("~/gone.txt")
        let result = try await fixture.resolve([node])
        #expect(result.entries.count == 1)
        #expect(result.entry("gone.txt")?.status == .missing)
        #expect(result.includedEntries.isEmpty)
        #expect(result.issues == [NodeIssue(nodeID: node.id, status: .missing, path: "~/gone.txt")])
    }

    @Test func movedItemIsFoundThroughBookmark() async throws {
        await fixture.fileSystem.addFile("/Users/test/New/license.txt", size: 7)
        fixture.bookmarks.simulateMove(from: "/Users/test/Old/license.txt", to: "/Users/test/New/license.txt")
        let bookmark = Data("/Users/test/Old/license.txt".utf8)
        let node = ResolverFixture.item("~/Old/license.txt", bookmark: bookmark)
        let result = try await fixture.resolve([node])
        let entry = try #require(result.entry("license.txt"))
        #expect(entry.status == .moved)
        #expect(entry.sourceURL.path(percentEncoded: false) == "/Users/test/New/license.txt")
        #expect(result.includedEntries.count == 1)
        #expect(result.issues == [NodeIssue(nodeID: node.id, status: .moved, path: "~/New/license.txt")])
        #expect(!result.issues.contains { $0.status.isWarning })
    }

    @Test func movedItemThatNeedsRootKeepsTheRootStatusAndStillReportsTheMove() async throws {
        await fixture.fileSystem.addFile("/Users/test/New/root.conf", size: 7, access: .needsRoot)
        fixture.bookmarks.simulateMove(from: "/Users/test/Old/root.conf", to: "/Users/test/New/root.conf")
        let node = ResolverFixture.item("~/Old/root.conf", bookmark: Data("/Users/test/Old/root.conf".utf8))
        let result = try await fixture.resolve([node])
        #expect(result.entry("root.conf")?.status == .needsRoot)
        #expect(result.issues.contains(NodeIssue(nodeID: node.id, status: .moved, path: "~/New/root.conf")))
    }

    @Test func bookmarkPointingNowhereStaysMissing() async throws {
        let bookmark = Data("/Users/test/Old/license.txt".utf8)
        let result = try await fixture.resolve([ResolverFixture.item("~/Old/license.txt", bookmark: bookmark)])
        #expect(result.entry("license.txt")?.status == .missing)
    }

    @Test(arguments: [
        (FileAccess.needsRoot, EntryStatus.needsRoot),
        (.systemProtected, .systemProtected),
        (.noAccess, .noAccess),
    ])
    func accessBecomesStatus(access: FileAccess, expected: EntryStatus) async throws {
        await fixture.fileSystem.addFile("/etc/protected.conf", size: 3, access: access)
        let result = try await fixture.resolve([ResolverFixture.item("/etc/protected.conf")])
        #expect(result.entry("protected.conf")?.status == expected)
        #expect(result.needsRoot == (expected == .needsRoot))
        #expect(result.issues.map(\.status) == (expected.isWarning ? [expected] : []))
    }

    @Test func fullDiskAccessDependsOnPermission() async throws {
        await fixture.fileSystem.addFile("/Users/test/Library/Mail/x.emlx", size: 3, access: .needsFullDiskAccess)
        let tree = [ResolverFixture.item("~/Library/Mail/x.emlx")]
        fixture.permissions.setFullDiskAccess(false)
        #expect(try await fixture.resolve(tree).entries.first?.status == .needsFullDiskAccess)
        fixture.permissions.setFullDiskAccess(true)
        #expect(try await fixture.resolve(tree).entries.first?.status == .noAccess)
    }

    @Test func unreadableFolderIsNotDescended() async throws {
        await fixture.fileSystem.addDirectory("/Users/test/Private", access: .noAccess)
        await fixture.fileSystem.addFile("/Users/test/Private/a.txt", size: 1)
        let result = try await fixture.resolve([ResolverFixture.item("~/Private")])
        #expect(result.targetPaths == ["Private"])
        #expect(result.entry("Private")?.status == .noAccess)
    }

    @Test func unreadableFilesInFolderYieldOneIssue() async throws {
        await fixture.fileSystem.addFile("/Users/test/Docs/a.txt", size: 1, access: .noAccess)
        await fixture.fileSystem.addFile("/Users/test/Docs/b.txt", size: 1, access: .noAccess)
        await fixture.fileSystem.addFile("/Users/test/Docs/c.txt", size: 1)
        let result = try await fixture.resolve([ResolverFixture.item("~/Docs")])
        #expect(result.fileCount == 1)
        #expect(result.issues.map(\.path) == ["~/Docs/a.txt"])
    }

    @Test func rootDropOriginalPathRecreatesLocation() async throws {
        await fixture.fileSystem.addFile("/Users/test/.ssh/config", size: 1)
        await fixture.fileSystem.addFile("/Users/test/.zshrc", size: 1)
        let tree = [
            ResolverFixture.item("~/.ssh"),
            ResolverFixture.folder("Shell", [ResolverFixture.item("~/.zshrc")]),
        ]
        let original = try await fixture.resolve(tree, rootDrop: .originalPath)
        #expect(original.targetPaths == ["Shell/.zshrc", "Users/test/.ssh", "Users/test/.ssh/config"])
        let flat = try await fixture.resolve(tree, rootDrop: .flat)
        #expect(flat.targetPaths == [".ssh", ".ssh/config", "Shell/.zshrc"])
    }

    @Test func cancellationStopsResolution() async {
        await fixture.fileSystem.addFile("/Users/test/a.txt", size: 1)
        let resolver = fixture.resolver()
        let collection = ResolverFixture.collection([ResolverFixture.item("~/a.txt")])
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await resolver.resolve(collection)
        }
        await #expect(throws: MacselectError.cancelled) { try await task.value }
    }
}
