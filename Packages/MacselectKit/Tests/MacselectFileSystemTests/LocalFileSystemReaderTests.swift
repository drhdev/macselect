import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectFileSystem

@Suite struct LocalFileSystemReaderTests {
    let reader = LocalFileSystemReader()

    // MARK: item(at:)

    @Test func itemReportsMetadata() async throws {
        try await TestDirectory.with { directory in
            let url = try TestFiles.file("notes.txt", in: directory, contents: "hello")
            let date = Date(timeIntervalSince1970: 1_700_000_000)
            try FileManager.default.setAttributes(
                [.modificationDate: date], ofItemAtPath: url.path(percentEncoded: false))

            let item = try await reader.item(at: url)

            #expect(item.name == "notes.txt")
            #expect(item.size == 5)
            #expect(!item.isDirectory)
            #expect(!item.isHidden)
            #expect(item.access == .readable)
            #expect(item.modificationDate == date)
            #expect(item.creationDate != nil)
        }
    }

    @Test func itemDetectsFoldersPackagesAndHiddenFiles() async throws {
        try await TestDirectory.with { directory in
            let folder = try TestFiles.folder("Folder", in: directory)
            let package = try TestFiles.folder("Tool.app", in: directory)
            let hidden = try TestFiles.file(".ssh/config", in: directory, contents: "Host *")

            let folderItem = try await reader.item(at: folder)
            let packageItem = try await reader.item(at: package)
            let hiddenItem = try await reader.item(at: hidden.deletingLastPathComponent())

            #expect(folderItem.isDirectory && !folderItem.isPackage)
            #expect(packageItem.isDirectory && packageItem.isPackage)
            #expect(hiddenItem.isHidden)
        }
    }

    @Test func itemReportsSymbolicLinksWithoutFollowingThem() async throws {
        try await TestDirectory.with { directory in
            let target = try TestFiles.folder("Target", in: directory)
            let link = directory.appending(path: "Link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

            let item = try await reader.item(at: link)

            #expect(item.isSymbolicLink)
            #expect(!item.isDirectory)
            #expect(item.access == .readable)
        }
    }

    @Test func itemClassifiesUnreadableFiles() async throws {
        try await TestDirectory.with { directory in
            let url = try TestFiles.file("secret.txt", in: directory, contents: "x")
            try TestFiles.setPermissions(0o000, of: url)
            defer { try? TestFiles.setPermissions(0o600, of: url) }

            let item = try await reader.item(at: url)

            #expect(item.access == .noAccess)
            #expect(item.access.entryStatus == .noAccess)
        }
    }

    @Test func itemThrowsSourceMissingForMissingItems() async throws {
        try await TestDirectory.with { directory in
            let error = await #expect(throws: MacselectError.self) {
                try await reader.item(at: directory.appending(path: "missing.txt"))
            }
            guard case .sourceMissing(let path) = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
            #expect(path.hasSuffix("missing.txt"))
        }
    }

    @Test func itemExistsAlsoForDanglingLinks() async throws {
        try await TestDirectory.with { directory in
            let file = try TestFiles.file("a.txt", in: directory)
            let link = directory.appending(path: "dangling")
            try FileManager.default.createSymbolicLink(
                at: link, withDestinationURL: directory.appending(path: "nowhere"))

            #expect(await reader.itemExists(at: file))
            #expect(await reader.itemExists(at: link))
            #expect(!(await reader.itemExists(at: directory.appending(path: "nothing"))))
        }
    }

    // MARK: contentsOfDirectory

    @Test func contentsAreSortedLikeTheFinderAndHideHiddenItemsOnRequest() async throws {
        try await TestDirectory.with { directory in
            try TestFiles.file("b10.txt", in: directory)
            try TestFiles.file("b2.txt", in: directory)
            try TestFiles.file("A.txt", in: directory)
            try TestFiles.file(".hidden", in: directory)
            try TestFiles.file("Sub/inner.txt", in: directory)

            let visible = try await reader.contentsOfDirectory(at: directory, includeHidden: false)
            let all = try await reader.contentsOfDirectory(at: directory, includeHidden: true)

            #expect(visible.map(\.name) == ["A.txt", "b2.txt", "b10.txt", "Sub"])
            #expect(Set(all.map(\.name)) == ["A.txt", "b2.txt", "b10.txt", "Sub", ".hidden"])
            #expect(all.first { $0.name == ".hidden" }?.isHidden == true)
            #expect(visible.first { $0.name == "Sub" }?.isDirectory == true)
        }
    }

    @Test func contentsKeepTheRequestedURLPrefix() async throws {
        try await TestDirectory.with { directory in
            try TestFiles.file("a.txt", in: directory)

            let items = try await reader.contentsOfDirectory(at: directory, includeHidden: false)

            let expected = directory.appending(path: "a.txt").path(percentEncoded: false)
            #expect(items.map { $0.url.path(percentEncoded: false) } == [expected])
        }
    }

    @Test func contentsMarkUnreadableChildFolders() async throws {
        try await TestDirectory.with { directory in
            let locked = try TestFiles.folder("Locked", in: directory)
            try TestFiles.setPermissions(0o000, of: locked)
            defer { try? TestFiles.setPermissions(0o700, of: locked) }

            let items = try await reader.contentsOfDirectory(at: directory, includeHidden: false)

            #expect(items.first { $0.name == "Locked" }?.access == .noAccess)
        }
    }

    @Test func contentsOfUnreadableFolderThrowAccessDenied() async throws {
        try await TestDirectory.with { directory in
            let locked = try TestFiles.folder("Locked", in: directory)
            try TestFiles.setPermissions(0o000, of: locked)
            defer { try? TestFiles.setPermissions(0o700, of: locked) }

            let error = await #expect(throws: MacselectError.self) {
                try await reader.contentsOfDirectory(at: locked, includeHidden: true)
            }
            guard case .accessDenied = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    @Test func contentsOfAFileOrMissingFolderThrow() async throws {
        try await TestDirectory.with { directory in
            let file = try TestFiles.file("a.txt", in: directory)

            let fileError = await #expect(throws: MacselectError.self) {
                try await reader.contentsOfDirectory(at: file, includeHidden: true)
            }
            let missingError = await #expect(throws: MacselectError.self) {
                try await reader.contentsOfDirectory(at: directory.appending(path: "gone"), includeHidden: true)
            }

            guard case .readFailed = fileError, case .sourceMissing = missingError else {
                Issue.record("Unexpected errors \(String(describing: fileError)), \(String(describing: missingError))")
                return
            }
        }
    }

    // MARK: subtree

    @Test func subtreeListsEverythingInPathOrderIncludingHiddenItemsAndPackages() async throws {
        try await TestDirectory.with { directory in
            let root = try TestFiles.folder("Root", in: directory)
            try TestFiles.file("b.txt", in: root)
            try TestFiles.file("a/z.txt", in: root)
            try TestFiles.file(".ssh/id_ed25519.pub", in: root)
            try TestFiles.file("Tool.app/Contents/Info.plist", in: root)

            let items = try await reader.subtree(at: root, excluding: [])

            #expect(
                TestFiles.relativePaths(items.map(\.url), below: root) == [
                    ".ssh", ".ssh/id_ed25519.pub", "Tool.app", "Tool.app/Contents", "Tool.app/Contents/Info.plist",
                    "a", "a/z.txt", "b.txt",
                ])
            #expect(items.allSatisfy { $0.access == .readable })
        }
    }

    @Test func subtreeSkipsExcludedNamesWithTheirContent() async throws {
        try await TestDirectory.with { directory in
            try TestFiles.file("keep.txt", in: directory)
            try TestFiles.file("scratch.tmp", in: directory)
            try TestFiles.file(".DS_Store", in: directory)
            try TestFiles.file("node_modules/lib/index.js", in: directory)
            try TestFiles.file("src/node_modules/x.js", in: directory)
            try TestFiles.file("src/main.swift", in: directory)

            let items = try await reader.subtree(at: directory, excluding: ExcludePattern.suggestedDefaults)

            #expect(
                TestFiles.relativePaths(items.map(\.url), below: directory) == [
                    "keep.txt", "src", "src/main.swift",
                ])
        }
    }

    @Test func subtreeReportsUnreadableFoldersInsteadOfFailing() async throws {
        try await TestDirectory.with { directory in
            try TestFiles.file("open/a.txt", in: directory)
            let locked = try TestFiles.folder("locked", in: directory)
            try TestFiles.file("inner.txt", in: locked)
            try TestFiles.setPermissions(0o000, of: locked)
            defer { try? TestFiles.setPermissions(0o700, of: locked) }

            let items = try await reader.subtree(at: directory, excluding: [])

            #expect(TestFiles.relativePaths(items.map(\.url), below: directory) == ["locked", "open", "open/a.txt"])
            #expect(items.first { $0.name == "locked" }?.access == .noAccess)
        }
    }

    @Test func subtreeFollowsALinkedRootAndReportsPathsBelowTheLink() async throws {
        try await TestDirectory.with { directory in
            let real = try TestFiles.folder("Real", in: directory)
            try TestFiles.file("x/y.txt", in: real)
            let link = directory.appending(path: "Alias")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

            let items = try await reader.subtree(at: link, excluding: [])

            let paths = items.map { $0.url.path(percentEncoded: false) }
            let linkPath = link.path(percentEncoded: false)
            #expect(paths.count == 2)
            #expect(paths.allSatisfy { $0.hasPrefix(linkPath + "/") })
        }
    }

    @Test func subtreeOfAFileIsEmptyAndOfAMissingItemThrows() async throws {
        try await TestDirectory.with { directory in
            let file = try TestFiles.file("a.txt", in: directory)

            #expect(try await reader.subtree(at: file, excluding: []).isEmpty)
            let error = await #expect(throws: MacselectError.self) {
                try await reader.subtree(at: directory.appending(path: "gone"), excluding: [])
            }
            guard case .sourceMissing = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    @Test func subtreeStopsWhenCancelled() async throws {
        try await TestDirectory.with { directory in
            try TestFiles.file("a.txt", in: directory)
            let reader = self.reader
            let task = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                return try await reader.subtree(at: directory, excluding: [])
            }
            let error = await #expect(throws: MacselectError.self) { try await task.value }
            #expect(error == .cancelled)
        }
    }
}
