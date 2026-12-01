import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectFileSystem

@Suite struct LocalFileWriterTests {
    let writer = LocalFileWriter()

    // MARK: Folders

    @Test func createDirectoryCreatesParentsAndRestrictsPermissions() async throws {
        try await TestDirectory.with { directory in
            let url = directory.appending(path: "a/b/c", directoryHint: .isDirectory)

            try await writer.createDirectory(at: url, ownerOnly: true)
            try await writer.createDirectory(at: url, ownerOnly: true)

            #expect(try TestFiles.permissions(of: url) == 0o700)
        }
    }

    @Test func createDirectoryFailsWhereAFileIs() async throws {
        try await TestDirectory.with { directory in
            let file = try TestFiles.file("taken", in: directory)

            let error = await #expect(throws: MacselectError.self) {
                try await writer.createDirectory(at: file, ownerOnly: false)
            }
            guard case .writeFailed = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    // MARK: Files

    @Test func writeReplacesAtomicallyWithOwnerOnlyPermissions() async throws {
        try await TestDirectory.with { directory in
            let url = directory.appending(path: "settings.json")

            try await writer.write(Data("first".utf8), to: url, ownerOnly: true)
            try await writer.write(Data("second".utf8), to: url, ownerOnly: true)

            #expect(try await writer.readData(at: url) == Data("second".utf8))
            #expect(try TestFiles.permissions(of: url) == 0o600)
            let leftovers = try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
            #expect(leftovers == ["settings.json"])
        }
    }

    @Test func writeLeavesNoTemporaryItemsInTheFolderOrItsParents() async throws {
        try await TestDirectory.with { directory in
            let folder = try TestFiles.folder("Volume/Collection", in: directory)
            let url = folder.appending(path: "manifest.json")
            try TestFiles.file("Volume/Collection/manifest.json", in: directory, contents: "old")

            try await writer.write(Data("new".utf8), to: url, ownerOnly: false)

            #expect(try await writer.readData(at: url) == Data("new".utf8))
            #expect(try contents(of: folder) == ["manifest.json"])
            #expect(try contents(of: directory.appending(path: "Volume")) == ["Collection"])
            #expect(try contents(of: directory) == ["Volume"])
            #expect(try everything(below: directory).allSatisfy { !$0.contains(".TemporaryItems") })
        }
    }

    @Test func writeWithoutOwnerOnlyUsesDefaultPermissions() async throws {
        try await TestDirectory.with { directory in
            let url = directory.appending(path: "README.txt")

            // A file created the usual way shows the default permissions (0666 minus the umask).
            let reference = try TestFiles.file("reference.txt", in: directory)

            try await writer.write(Data("read me".utf8), to: url, ownerOnly: false)

            #expect(try TestFiles.permissions(of: url) == TestFiles.permissions(of: reference))
        }
    }

    @Test func writeOverAnOwnerOnlyFileKeepsOwnerOnlyPermissions() async throws {
        try await TestDirectory.with { directory in
            let url = try TestFiles.file("secret.json", in: directory, contents: "old")
            try TestFiles.setPermissions(0o644, of: url)

            try await writer.write(Data("new".utf8), to: url, ownerOnly: true)

            #expect(try TestFiles.permissions(of: url) == 0o600)
            #expect(try contents(of: directory) == ["secret.json"])
        }
    }

    @Test func failedRenameLeavesNoTemporaryFile() async throws {
        try await TestDirectory.with { directory in
            let target = try TestFiles.folder("taken", in: directory)
            try TestFiles.file("taken/inside.txt", in: directory)

            let error = await #expect(throws: MacselectError.self) {
                try await writer.write(Data("x".utf8), to: target, ownerOnly: true)
            }
            guard case .writeFailed = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
            #expect(try contents(of: directory) == ["taken"])
            #expect(try contents(of: target) == ["inside.txt"])
        }
    }

    @Test func temporaryNameIsHiddenUniqueAndShort() {
        let url = URL(filePath: "/tmp/macselect-test/" + String(repeating: "ä", count: 300))
        let first = LocalFileWriter.temporarySibling(of: url)
        let second = LocalFileWriter.temporarySibling(of: url)

        #expect(first.deletingLastPathComponent() == url.deletingLastPathComponent())
        #expect(first.lastPathComponent.hasPrefix("."))
        #expect(first.lastPathComponent.hasSuffix(".tmp"))
        #expect(first != second)
        #expect(first.lastPathComponent.utf8.count < 255)
    }

    @Test func writeIntoMissingFolderFails() async throws {
        try await TestDirectory.with { directory in
            let error = await #expect(throws: MacselectError.self) {
                try await writer.write(Data("x".utf8), to: directory.appending(path: "no/such/file"), ownerOnly: false)
            }
            guard case .writeFailed = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    @Test func readDataOfMissingFileThrowsReadFailed() async throws {
        try await TestDirectory.with { directory in
            let error = await #expect(throws: MacselectError.self) {
                try await writer.readData(at: directory.appending(path: "missing.json"))
            }
            guard case .readFailed = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    @Test func appendLineCreatesTheFileAndAddsLineFeeds() async throws {
        try await TestDirectory.with { directory in
            let url = directory.appending(path: "history.jsonl")

            try await writer.appendLine(Data(#"{"run":1}"#.utf8), to: url)
            try await writer.appendLine(Data(#"{"run":2}"#.utf8), to: url)

            #expect(try await writer.readData(at: url) == Data("{\"run\":1}\n{\"run\":2}\n".utf8))
            #expect(try TestFiles.permissions(of: url) == 0o600)
        }
    }

    // MARK: Move and remove

    @Test func moveRenamesAndReplacesAnExistingFile() async throws {
        try await TestDirectory.with { directory in
            let source = try TestFiles.file("image.tmp", in: directory, contents: "new")
            let destination = try TestFiles.file("image.dmg", in: directory, contents: "old")

            try await writer.moveItem(from: source, to: destination)

            #expect(try await writer.readData(at: destination) == Data("new".utf8))
            #expect(!FileManager.default.fileExists(atPath: source.path(percentEncoded: false)))
        }
    }

    @Test func moveOfMissingItemThrowsSourceMissing() async throws {
        try await TestDirectory.with { directory in
            let error = await #expect(throws: MacselectError.self) {
                try await writer.moveItem(
                    from: directory.appending(path: "gone"), to: directory.appending(path: "target"))
            }
            guard case .sourceMissing = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    @Test func removeDeletesFoldersAndIgnoresMissingItems() async throws {
        try await TestDirectory.with { directory in
            let folder = try TestFiles.folder("Old", in: directory)
            try TestFiles.file("Old/a/b.txt", in: directory)

            try await writer.removeItem(at: folder)
            try await writer.removeItem(at: folder)

            #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
        }
    }

    // MARK: Extended attributes

    @Test func extendedAttributesRoundTrip() async throws {
        try await TestDirectory.with { directory in
            let url = try TestFiles.file("image.dmg", in: directory)
            let value = Data("collection-id".utf8)

            #expect(try await writer.extendedAttribute("local.macselect.test", at: url) == nil)
            try await writer.setExtendedAttribute("local.macselect.test", value: value, at: url)
            #expect(try await writer.extendedAttribute("local.macselect.test", at: url) == value)
            try await writer.setExtendedAttribute("local.macselect.test", value: Data(), at: url)
            #expect(try await writer.extendedAttribute("local.macselect.test", at: url) == Data())
        }
    }

    // MARK: Helpers

    /// Names in `folder`, hidden ones included, sorted.
    private func contents(of folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
    }

    /// Relative paths of every item below `folder`, hidden ones included.
    private func everything(below folder: URL) throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: folder.path(percentEncoded: false))
    }

    @Test func extendedAttributesOnMissingItemsThrow() async throws {
        try await TestDirectory.with { directory in
            let missing = directory.appending(path: "gone")

            let setError = await #expect(throws: MacselectError.self) {
                try await writer.setExtendedAttribute("local.macselect.test", value: Data([1]), at: missing)
            }
            let getError = await #expect(throws: MacselectError.self) {
                try await writer.extendedAttribute("local.macselect.test", at: missing)
            }
            guard case .sourceMissing = setError, case .sourceMissing = getError else {
                Issue.record("Unexpected errors \(String(describing: setError)), \(String(describing: getError))")
                return
            }
        }
    }
}
