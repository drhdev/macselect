import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectEngine

@Suite("CollectionResolver – order, conflicts, cache")
struct ResolverOrderAndConflictTests {
    let fixture = ResolverFixture()

    @Test func orderIsDeterministicAndFolderPrecedesContents() async throws {
        await fixture.fileSystem.addFile("/Users/test/a/z.txt", size: 1)
        await fixture.fileSystem.addFile("/Users/test/a b.txt", size: 1)
        await fixture.fileSystem.addFile("/Users/test/B.txt", size: 1)
        let tree = [
            ResolverFixture.item("~/B.txt"), ResolverFixture.item("~/a b.txt"), ResolverFixture.item("~/a"),
        ]
        let first = try await fixture.resolve(tree)
        #expect(first.targetPaths == ["a", "a/z.txt", "a b.txt", "B.txt"])
        let reversed = try await fixture.resolve(tree.reversed())
        #expect(reversed.targetPaths == first.targetPaths)
    }

    @Test(arguments: [
        ("a/b", "a b", true), ("a", "a/b", true), ("A", "b", true), ("a", "A", false), ("x/y", "x", false),
    ])
    func pathComparison(lhs: String, rhs: String, expected: Bool) {
        #expect(CollectionResolver.precedes(lhs, rhs) == expected)
    }

    @Test func duplicateTargetPathIsAConflict() async throws {
        await fixture.fileSystem.addFile("/Users/test/.ssh/config", size: 1)
        await fixture.fileSystem.addFile("/Users/test/.git/config", size: 2)
        let first = ResolverFixture.item("~/.git/config")
        let second = ResolverFixture.item("~/.ssh/config")
        let result = try await fixture.resolve([ResolverFixture.folder("Config", [first, second])])
        #expect(result.targetPaths == ["Config/config"])
        #expect(result.entries.first?.nodeID == first.id)
        #expect(
            result.conflicts == [
                PathConflict(
                    targetPath: "Config/config", nodeIDs: [first.id, second.id], suggestedName: "config (ssh)")
            ])
    }

    @Test func conflictsIgnoreCase() async throws {
        await fixture.fileSystem.addFile("/Users/test/One/Readme.md", size: 1)
        await fixture.fileSystem.addFile("/Users/test/Two/README.md", size: 1)
        let result = try await fixture.resolve([
            ResolverFixture.item("~/One/Readme.md"), ResolverFixture.item("~/Two/README.md"),
        ])
        #expect(result.entries.count == 1)
        #expect(result.conflicts.first?.suggestedName == "README (Two).md")
    }

    @Test func foldersAtTheSamePlaceMerge() async throws {
        await fixture.fileSystem.addFile("/Users/test/A/Keys/one", size: 1)
        await fixture.fileSystem.addFile("/Users/test/B/Keys/two", size: 1)
        let result = try await fixture.resolve([ResolverFixture.item("~/A/Keys"), ResolverFixture.item("~/B/Keys")])
        #expect(result.targetPaths == ["Keys", "Keys/one", "Keys/two"])
        #expect(result.conflicts.isEmpty)
    }

    @Test(arguments: [
        ("/Users/test/.ssh/config", "Config/config", "config (ssh)"),
        ("/Users/test/Docs/report.pdf", "report.pdf", "report (Docs).pdf"),
        ("/Users/test/.zshrc", ".zshrc", ".zshrc (test)"),
        ("/top.txt", "top.txt", "top (2).txt"),
    ])
    func suggestedNames(source: String, target: String, expected: String) {
        let entry = ResolvedEntry(
            nodeID: NodeID(), sourceURL: URL(filePath: source), targetPath: target, isDirectory: false, size: 0,
            modificationDate: nil, status: .ok)
        #expect(ConflictDetector.suggestedName(for: entry) == expected)
    }

    @Test func cacheReusesResultUntilChangedOrExpired() async throws {
        await fixture.fileSystem.addFile("/Users/test/a.txt", size: 1)
        let resolver = fixture.resolver(cacheLifetime: 2)
        let collection = ResolverFixture.collection([ResolverFixture.item("~/a.txt")])
        let first = try await resolver.resolve(collection)
        await fixture.fileSystem.addFile("/Users/test/a.txt", size: 5)
        #expect(try await resolver.resolve(collection) == first)

        await resolver.invalidateCache()
        #expect(try await resolver.resolve(collection).totalBytes == 5)

        await fixture.fileSystem.addFile("/Users/test/a.txt", size: 9)
        fixture.clock.advance(by: 3)
        #expect(try await resolver.resolve(collection).totalBytes == 9)

        var changed = collection
        changed.tree.append(ResolverFixture.item("~/missing"))
        #expect(try await resolver.resolve(changed).entries.count == 2)
    }

    @Test func conceptSampleResolves() async throws {
        await fixture.fileSystem.addFile(
            "/Users/test/Documents/Enpass/Backups/v1.enpassbackup", size: 3, modified: fixture.daysAgo(3))
        await fixture.fileSystem.addFile("/Users/test/Library/Preferences/in.sinew.Enpass-Desktop.plist", size: 4)
        let result = try await fixture.resolver().resolve(SampleCollections.enpass)
        #expect(result.targetPaths == ["in.sinew.Enpass-Desktop.plist", "v1.enpassbackup"])
        #expect(result.collectionID == SampleCollections.enpass.id)
        #expect(result.resolvedAt == fixture.clock.now)
    }
}
