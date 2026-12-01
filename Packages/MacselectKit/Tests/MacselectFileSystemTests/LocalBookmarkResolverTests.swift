import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectFileSystem

@Suite struct LocalBookmarkResolverTests {
    let resolver = LocalBookmarkResolver()

    @Test func bookmarkResolvesToTheSameItem() async throws {
        try await TestDirectory.with { directory in
            let file = try TestFiles.file("License.txt", in: directory, contents: "key")

            let bookmark = try await resolver.makeBookmark(for: file)
            let resolution = try await resolver.resolveBookmark(bookmark)

            #expect(TestFiles.canonical(resolution.url) == TestFiles.canonical(file))
            #expect(!resolution.isStale)
        }
    }

    @Test func bookmarkFindsAMovedItemAndMarksItStale() async throws {
        try await TestDirectory.with { directory in
            let original = try TestFiles.file("Keys/pubring.kbx", in: directory, contents: "ring")
            let bookmark = try await resolver.makeBookmark(for: original)
            let movedFolder = try TestFiles.folder("Archive", in: directory)
            let moved = movedFolder.appending(path: "pubring-renamed.kbx")
            try FileManager.default.moveItem(at: original, to: moved)

            let resolution = try await resolver.resolveBookmark(bookmark)

            #expect(TestFiles.canonical(resolution.url) == TestFiles.canonical(moved))
            #expect(resolution.isStale)
        }
    }

    @Test func bookmarkToADeletedItemThrowsSourceMissingWithTheOldPath() async throws {
        try await TestDirectory.with { directory in
            let file = try TestFiles.file("gone.txt", in: directory)
            let bookmark = try await resolver.makeBookmark(for: file)
            try FileManager.default.removeItem(at: file)

            let error = await #expect(throws: MacselectError.self) { try await resolver.resolveBookmark(bookmark) }

            guard case .sourceMissing(let path) = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
            #expect(path.hasSuffix("gone.txt"))
        }
    }

    @Test func makingABookmarkForAMissingItemThrows() async throws {
        try await TestDirectory.with { directory in
            let error = await #expect(throws: MacselectError.self) {
                try await resolver.makeBookmark(for: directory.appending(path: "missing"))
            }
            guard case .sourceMissing = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    @Test func garbageDataThrowsSourceMissing() async {
        let error = await #expect(throws: MacselectError.self) {
            try await resolver.resolveBookmark(Data("not a bookmark".utf8))
        }
        #expect(error == .sourceMissing(path: ""))
    }
}
