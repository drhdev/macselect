import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDiskImage

/// Stage 2: real `hdiutil` round trip in a test folder. Disabled unless `SystemTests.isEnabled` (Phase T only).
/// Everything is recorded in the ledger before it is created; the image is detached in every case.
@Suite("HdiutilDiskImageService (system)", .tags(.system), .enabled(if: SystemTests.isEnabled))
struct HdiutilSystemTests {
    @Test func createAttachConvertVerifyChangePassword() async throws {
        try await TestDirectory.with { directory in
            let service = HdiutilDiskImageService(
                runner: SystemProcessRunner(),
                mountRoot: directory.appending(path: "mounts", directoryHint: .isDirectory))
            let password = SecretData("macselect-test-\(UUID().uuidString)")
            let volumeName = "macselect-test-\(UUID().uuidString.prefix(8))"
            let sparse = directory.appending(path: "run.sparseimage")

            try Ledger.record(kind: "file", identifier: volumeName, path: sparse)
            let created = try await service.create(
                CreateImageRequest(
                    url: sparse, volumeName: volumeName, sizeBytes: 64 * 1024 * 1024, format: .sparseImage),
                password: password)

            try Ledger.record(kind: "image", identifier: volumeName, path: created)
            let mounted = try await service.attach(created, password: password)
            do {
                try Data("hello".utf8).write(to: mounted.mountPoint.appending(path: "hello.txt"))
                #expect(try await service.attachedImages().contains { $0.devicePath == mounted.devicePath })
            } catch {
                try? await service.detach(mounted, force: true)
                throw error
            }
            try await service.detach(mounted, force: false)

            let final = directory.appending(path: "\(volumeName).dmg")
            try Ledger.record(kind: "file", identifier: volumeName, path: final)
            let converted = try await service.convert(
                ConvertImageRequest(source: created, destination: final, format: .compressed), password: password)
            try await service.verify(converted, password: password)

            let newPassword = SecretData("macselect-test-new-\(UUID().uuidString)")
            try await service.changePassword(of: converted, from: password, to: newPassword)
            await #expect(throws: MacselectError.passwordIncorrect) {
                try await service.verify(converted, password: password)
            }
            try await service.verify(converted, password: newPassword)
        }
    }
}

/// Appends one JSON Lines entry to the ledger (`kind`, `identifier`, `path`) before something is created.
private enum Ledger {
    struct Entry: Encodable {
        var kind: String
        var identifier: String
        var path: String
    }

    static func record(kind: String, identifier: String, path: URL) throws {
        let ledger = try #require(SystemTests.ledgerURL)
        var line = try JSONEncoder().encode(
            Entry(kind: kind, identifier: identifier, path: path.path(percentEncoded: false)))
        line.append(0x0A)
        if !FileManager.default.fileExists(atPath: ledger.path(percentEncoded: false)) {
            try Data().write(to: ledger, options: .atomic)
        }
        let handle = try FileHandle(forWritingTo: ledger)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }
}
