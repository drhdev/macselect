import CryptoKit
import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Synchronization
import Testing

@testable import MacselectFileSystem

@Suite struct LocalFileCopierTests {
    let copier = LocalFileCopier()
    let writer = LocalFileWriter()

    /// SHA-256 of "abc" (FIPS 180-2 test vector).
    static let abcDigest = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    /// SHA-256 of the empty input.
    static let emptyDigest = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

    // MARK: Content and checksum

    @Test func copyTransfersContentAndReturnsSHA256() async throws {
        try await TestDirectory.with { directory in
            let source = try TestFiles.file("abc.txt", in: directory, contents: "abc")
            let destination = directory.appending(path: "out/nested/abc.txt")

            let result = try await copier.copyFile(from: source, to: destination) { _ in }

            #expect(result == CopyResult(bytes: 3, sha256: Self.abcDigest))
            #expect(try Data(contentsOf: destination) == Data("abc".utf8))
        }
    }

    @Test func hashingSpansSeveralBuffers() async throws {
        try await TestDirectory.with { directory in
            let data = TestFiles.bytes(count: StreamingHasher.bufferSize * 3 + 12_345)
            let source = try TestFiles.file("big.bin", in: directory, data: data)
            let expected = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let reported = Mutex<[Int64]>([])

            let result = try await copier.copyFile(from: source, to: directory.appending(path: "copy.bin")) { bytes in
                reported.withLock { $0.append(bytes) }
            }

            #expect(result.sha256 == expected)
            #expect(result.bytes == Int64(data.count))
            #expect(try await copier.sha256(of: source) == expected)
            let values = reported.withLock { $0 }
            #expect(values.last == Int64(data.count))
            #expect(values == values.sorted() && Set(values).count == values.count)
        }
    }

    @Test func sha256OfEmptyFile() async throws {
        try await TestDirectory.with { directory in
            let url = try TestFiles.file("empty", in: directory)

            #expect(try await copier.sha256(of: url) == Self.emptyDigest)
            let result = try await copier.copyFile(from: url, to: directory.appending(path: "empty-copy")) { _ in }
            #expect(result == CopyResult(bytes: 0, sha256: Self.emptyDigest))
        }
    }

    // MARK: Metadata

    @Test func copyPreservesPermissionsDatesAttributesAndTags() async throws {
        try await TestDirectory.with { directory in
            let source = try TestFiles.file("key.pem", in: directory, contents: "-----BEGIN-----")
            let date = Date(timeIntervalSince1970: 1_600_000_000)
            try FileManager.default.setAttributes(
                [.modificationDate: date, .posixPermissions: 0o640], ofItemAtPath: source.path(percentEncoded: false))
            try await writer.setExtendedAttribute("local.macselect.test", value: Data("meta".utf8), at: source)
            var resourceSource = source
            var tags = URLResourceValues()
            tags.tagNames = ["Red"]
            try resourceSource.setResourceValues(tags)
            let destination = directory.appending(path: "copy/key.pem")

            _ = try await copier.copyFile(from: source, to: destination) { _ in }

            let attributes = try FileManager.default.attributesOfItem(atPath: destination.path(percentEncoded: false))
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o640)
            #expect(attributes[.modificationDate] as? Date == date)
            #expect(try await writer.extendedAttribute("local.macselect.test", at: destination) == Data("meta".utf8))
            let copiedTags = try destination.resourceValues(forKeys: [.tagNamesKey]).tagNames
            #expect(copiedTags == ["Red"])
        }
    }

    @Test func copyReplacesAnExistingDestination() async throws {
        try await TestDirectory.with { directory in
            let source = try TestFiles.file("a.txt", in: directory, contents: "abc")
            let destination = try TestFiles.file("b.txt", in: directory, contents: "older and longer content")

            let result = try await copier.copyFile(from: source, to: destination) { _ in }

            #expect(result.sha256 == Self.abcDigest)
            #expect(try Data(contentsOf: destination) == Data("abc".utf8))
        }
    }

    @Test func symbolicLinksAreCopiedAsLinks() async throws {
        try await TestDirectory.with { directory in
            let link = directory.appending(path: "link")
            try FileManager.default.createSymbolicLinkAt(link, destinationPath: "target/file.txt")
            let destination = directory.appending(path: "copy/link")

            let result = try await copier.copyFile(from: link, to: destination) { _ in }

            let copiedTarget = try FileManager.default.destinationOfSymbolicLink(
                atPath: destination.path(percentEncoded: false))
            #expect(copiedTarget == "target/file.txt")
            #expect(result.sha256 == StreamingHasher.hash(Data("target/file.txt".utf8)))
            #expect(try await copier.sha256(of: link) == result.sha256)
        }
    }

    // MARK: Errors

    @Test func missingSourceThrowsSourceMissing() async throws {
        try await TestDirectory.with { directory in
            let error = await #expect(throws: MacselectError.self) {
                try await copier.copyFile(
                    from: directory.appending(path: "gone"), to: directory.appending(path: "copy")
                ) { _ in }
            }
            guard case .sourceMissing = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
        }
    }

    @Test func unreadableSourceThrowsAccessDeniedAndLeavesNothing() async throws {
        try await TestDirectory.with { directory in
            let source = try TestFiles.file("locked.txt", in: directory, contents: "x")
            try TestFiles.setPermissions(0o000, of: source)
            defer { try? TestFiles.setPermissions(0o600, of: source) }
            let destination = directory.appending(path: "copy.txt")

            let error = await #expect(throws: MacselectError.self) {
                try await copier.copyFile(from: source, to: destination) { _ in }
            }
            guard case .accessDenied = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
            #expect(!FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)))
        }
    }

    @Test func foldersAreNotCopiedAsFiles() async throws {
        try await TestDirectory.with { directory in
            let folder = try TestFiles.folder("Folder", in: directory)

            let copyError = await #expect(throws: MacselectError.self) {
                try await copier.copyFile(from: folder, to: directory.appending(path: "copy")) { _ in }
            }
            let hashError = await #expect(throws: MacselectError.self) { try await copier.sha256(of: folder) }
            guard case .readFailed = copyError, case .readFailed = hashError else {
                Issue.record("Unexpected errors \(String(describing: copyError)), \(String(describing: hashError))")
                return
            }
        }
    }

    // MARK: Cancellation

    @Test func cancelledBeforeStartCopiesNothing() async throws {
        try await TestDirectory.with { directory in
            let source = try TestFiles.file("a.txt", in: directory, contents: "abc")
            let destination = directory.appending(path: "copy.txt")
            let copier = self.copier
            let task = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                return try await copier.copyFile(from: source, to: destination) { _ in }
            }

            let error = await #expect(throws: MacselectError.self) { try await task.value }

            #expect(error == .cancelled)
            #expect(!FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)))
        }
    }

    @Test func cancellationDuringTheCopyRemovesThePartialFile() async throws {
        try await TestDirectory.with { directory in
            let data = TestFiles.bytes(count: StreamingHasher.bufferSize * 4)
            let source = try TestFiles.file("big.bin", in: directory, data: data)
            let destination = directory.appending(path: "copy.bin")
            let copier = self.copier
            let task = Task {
                try await copier.copyFile(from: source, to: destination) { _ in
                    // Progress runs on the copying task, so this cancels the copy after its first chunk.
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }

            let error = await #expect(throws: MacselectError.self) { try await task.value }

            #expect(error == .cancelled)
            #expect(!FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)))
        }
    }
}

extension FileManager {
    /// Creates a relative symbolic link, which `createSymbolicLink(at:withDestinationURL:)` cannot.
    fileprivate func createSymbolicLinkAt(_ url: URL, destinationPath: String) throws {
        try createSymbolicLink(atPath: url.path(percentEncoded: false), withDestinationPath: destinationPath)
    }
}
