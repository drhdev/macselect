import Foundation
import Testing

@testable import MacselectModel

@Suite("Support")
struct SupportTests {
    @Test func homePathAbbreviation() {
        #expect(HomeDirectoryPath.abbreviate("/Users/a/.ssh", home: "/Users/a") == "~/.ssh")
        #expect(HomeDirectoryPath.abbreviate("/Users/a", home: "/Users/a/") == "~")
        #expect(HomeDirectoryPath.abbreviate("/Users/ab/x", home: "/Users/a") == "/Users/ab/x")
        #expect(HomeDirectoryPath.expand("~/.ssh", home: "/Users/a") == "/Users/a/.ssh")
        #expect(HomeDirectoryPath.expand("/etc/hosts", home: "/Users/a") == "/etc/hosts")
    }

    @Test func sourceRefResolves() {
        let ref = SourceRef(url: URL(filePath: "/Users/a/Documents/x.txt"), home: URL(filePath: "/Users/a"))
        #expect(ref.path == "~/Documents/x.txt")
        #expect(ref.resolvedURL(home: URL(filePath: "/Users/b")).path() == "/Users/b/Documents/x.txt")
        #expect(ref.displayName == "x.txt")
    }

    @Test func sourceRefAbbreviatesHomeWithSpace() {
        let home = URL(filePath: "/Users/Jane Doe")
        let ref = SourceRef(url: URL(filePath: "/Users/Jane Doe/My Files/x.txt"), home: home)
        #expect(ref.path == "~/My Files/x.txt")
        #expect(ref.resolvedURL(home: home).path(percentEncoded: false) == "/Users/Jane Doe/My Files/x.txt")
    }

    @Test func migrationLeavesCurrentVersionUntouched() throws {
        let data = Data(ConceptExampleFixture.json.utf8)
        #expect(try SchemaMigration.migrate(data) == data)
        #expect(SchemaMigration.schemaVersion(of: data) == 1)
    }

    @Test func resolvedCollectionTotals() {
        let node = NodeID()
        let entries = [
            ResolvedEntry(
                nodeID: node, sourceURL: URL(filePath: "/a"), targetPath: "a", isDirectory: false, size: 10,
                modificationDate: nil, status: .ok),
            ResolvedEntry(
                nodeID: node, sourceURL: URL(filePath: "/b"), targetPath: "b", isDirectory: false, size: 5,
                modificationDate: nil, status: .missing),
            ResolvedEntry(
                nodeID: node, sourceURL: URL(filePath: "/c"), targetPath: "c", isDirectory: false, size: 7,
                modificationDate: nil, status: .needsRoot),
        ]
        let resolved = ResolvedCollection(collectionID: CollectionID(), resolvedAt: .now, entries: entries)
        #expect(resolved.fileCount == 2)
        #expect(resolved.totalBytes == 17)
        #expect(resolved.needsRoot)
    }
}
