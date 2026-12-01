import CryptoKit
import Darwin
import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

/// Stage 2 (plan §10, T1): the real `LocalFileCopier` copies into a mounted encrypted APFS image (another volume,
/// as in every run) and keeps permissions, dates and extended attributes; its SHA-256 matches a hash streamed
/// separately with CryptoKit. Disabled unless `SystemTests.isEnabled`.
@Suite("Copying into an encrypted image (system)", .tags(.system), .enabled(if: SystemTests.isEnabled))
struct CopyIntoImageSystemTests {
    static let attributeName = "local.macselect.test.attribute"

    @Test func copyKeepsMetadataAndChecksum() async throws {
        try await IntegrationEnvironment.with { environment in
            // Several hashing buffers' worth of non-repeating bytes.
            var generator = SystemRandomNumberGenerator()
            let data = Data(
                (0..<(9 * 1024 * 1024 + 17)).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
            let source = try environment.makeSource(files: ["secret.key": data]).appending(path: "secret.key")
            let modified = Date(timeIntervalSince1970: 1_700_000_000)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o640, .modificationDate: modified],
                ofItemAtPath: source.path(percentEncoded: false))
            try await environment.writer.setExtendedAttribute(
                Self.attributeName, value: Data("metadata".utf8), at: source)

            let sparse = environment.directory.appending(path: "Images/copy.sparseimage")
            try FileManager.default.createDirectory(
                at: sparse.deletingLastPathComponent(), withIntermediateDirectories: true)
            let created = try await environment.images.create(
                CreateImageRequest(
                    url: sparse, volumeName: environment.collectionName, sizeBytes: 64 * 1024 * 1024,
                    format: .sparseImage),
                password: environment.password)
            let mounted = try await environment.images.attach(created, password: environment.password)

            var thrown: (any Error)?
            do {
                let target = mounted.mountPoint.appending(path: "Documents/secret.key")
                let result = try await environment.copier.copyFile(from: source, to: target) { _ in }

                let expected = try Self.streamedSHA256(of: source)
                #expect(result.sha256 == expected)
                #expect(result.bytes == Int64(data.count))
                #expect(try await environment.copier.sha256(of: target) == expected)

                let attributes = try FileManager.default.attributesOfItem(atPath: target.path(percentEncoded: false))
                #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o640)
                #expect(attributes[.modificationDate] as? Date == modified)
                #expect(
                    try await environment.writer.extendedAttribute(Self.attributeName, at: target)
                        == Data("metadata".utf8))
            } catch {
                thrown = error
            }
            try await environment.images.detach(mounted, force: thrown != nil)
            if let thrown { throw thrown }
        }
    }

    /// SHA-256 read in 1 MiB chunks, independent of the copier's own hashing.
    static func streamedSHA256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
