import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@Suite("InMemoryFileSystem")
struct InMemoryFileSystemTests {
    @Test func addFileCreatesParentsAndListsContents() async throws {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addFile("/Users/test/Docs/a.txt", contents: Data("A".utf8))
        await fileSystem.addFile("/Users/test/Docs/.hidden", size: 3)
        let visible = try await fileSystem.contentsOfDirectory(
            at: URL(filePath: "/Users/test/Docs"), includeHidden: false)
        #expect(visible.map(\.name) == ["a.txt"])
        let all = try await fileSystem.contentsOfDirectory(at: URL(filePath: "/Users/test/Docs"), includeHidden: true)
        #expect(all.count == 2)
    }

    @Test func copyReportsChecksum() async throws {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addFile("/src/file", contents: Data("abc".utf8))
        let result = try await fileSystem.copyFile(
            from: URL(filePath: "/src/file"), to: URL(filePath: "/dst/file"), progress: { _ in })
        #expect(result.bytes == 3)
        #expect(result.sha256 == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(await fileSystem.contents(of: "/dst/file") == Data("abc".utf8))
    }

    @Test func unreadableFileThrowsAccessDenied() async {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addFile("/secret", size: 1, access: .noAccess)
        await #expect(throws: MacselectError.accessDenied(path: "/secret")) {
            _ = try await fileSystem.copyFile(
                from: URL(filePath: "/secret"), to: URL(filePath: "/copy"), progress: { _ in })
        }
    }

    @Test func missingFileThrowsSourceMissing() async {
        let fileSystem = InMemoryFileSystem()
        await #expect(throws: MacselectError.sourceMissing(path: "/nope")) {
            _ = try await fileSystem.item(at: URL(filePath: "/nope"))
        }
    }

    @Test func subtreeHonorsExcludes() async throws {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addFile("/root/keep.txt", size: 1)
        await fileSystem.addFile("/root/agent.sock", size: 1)
        let items = try await fileSystem.subtree(at: URL(filePath: "/root"), excluding: ["*.sock"])
        #expect(items.map(\.name).contains("keep.txt"))
        #expect(!items.map(\.name).contains("agent.sock"))
    }
}
