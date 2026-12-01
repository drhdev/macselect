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

            try TestLedger.record(kind: .file, identifier: volumeName, path: sparse)
            let created = try await service.create(
                CreateImageRequest(
                    url: sparse, volumeName: volumeName, sizeBytes: 64 * 1024 * 1024, format: .sparseImage),
                password: password)

            try TestLedger.record(kind: .image, identifier: volumeName, path: created)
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
            try TestLedger.record(kind: .file, identifier: volumeName, path: final)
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

    @Test func sparseBundleKeepsChangesAcrossAttachments() async throws {
        try await TestDirectory.with { directory in
            let service = HdiutilDiskImageService(
                runner: SystemProcessRunner(),
                mountRoot: directory.appending(path: "mounts", directoryHint: .isDirectory))
            let password = SecretData("macselect-test-\(UUID().uuidString)")
            let volumeName = "macselect-test-\(UUID().uuidString.prefix(8))"
            let bundle = directory.appending(path: "\(volumeName).sparsebundle", directoryHint: .isDirectory)

            try TestLedger.record(kind: .image, identifier: volumeName, path: bundle)
            let created = try await service.create(
                CreateImageRequest(
                    url: bundle, volumeName: volumeName, sizeBytes: 256 * 1024 * 1024, format: .sparseBundle),
                password: password)

            try await Self.withAttached(created, service: service, password: password) { root in
                try Data("version 1".utf8).write(to: root.appending(path: "change.txt"))
                try Data(repeating: 0x42, count: 8 * 1024 * 1024).write(to: root.appending(path: "remove.bin"))
            }
            try await Self.withAttached(created, service: service, password: password) { root in
                #expect(try Data(contentsOf: root.appending(path: "change.txt")) == Data("version 1".utf8))
                try Data("version 2".utf8).write(to: root.appending(path: "change.txt"))
                try FileManager.default.removeItem(at: root.appending(path: "remove.bin"))
            }
            try await service.compact(created, password: password)
            try await Self.withAttached(created, service: service, password: password) { root in
                let text = try Data(contentsOf: root.appending(path: "change.txt"))
                #expect(text == Data("version 2".utf8))
                #expect(!FileManager.default.fileExists(atPath: root.appending(path: "remove.bin").path()))
            }
            let attached = try await service.attachedImages()
            #expect(!attached.contains { $0.imageURL.lastPathComponent == created.lastPathComponent })
        }
    }

    /// Attaches the image, runs `body` with its mount point and detaches it in every case.
    private static func withAttached(
        _ image: URL, service: HdiutilDiskImageService, password: SecretData, _ body: (URL) throws -> Void
    ) async throws {
        let mounted = try await service.attach(image, password: password)
        var thrown: (any Error)?
        do {
            try body(mounted.mountPoint)
        } catch {
            thrown = error
        }
        try await service.detach(mounted, force: thrown != nil)
        if let thrown { throw thrown }
    }
}
