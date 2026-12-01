import CryptoKit
import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

/// Stage 2 (plan §10, T1): complete runs through `RunExecutor` with the real adapters into a local test
/// destination. Disabled unless `SystemTests.isEnabled` (Phase T only, via `run-system-tests.sh`).
@Suite("Runs with real adapters (system)", .tags(.system), .enabled(if: SystemTests.isEnabled))
struct RunSystemTests {
    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    @Test func newImageRunLandsVerifiedAtTheDestination() async throws {
        try await IntegrationEnvironment.with { environment in
            let files = [
                "a.txt": Data("alpha".utf8),
                "nested/b.txt": Data("beta".utf8),
                "nested/deeper/c.bin": Data(repeating: 0x5A, count: 256 * 1024),
            ]
            let source = try environment.makeSource(files: files)
            let destination = try environment.makeDestination()
            let collection = environment.collection(source: source, destination: destination)

            let snapshots = await environment.run(collection)

            #expect(snapshots.last?.outcome == .succeeded)
            let image = destination.appending(path: "\(collection.name)_1.dmg")
            #expect(try environment.items(in: destination) == ["\(collection.name)_1.dmg"])
            try await environment.images.verify(image, password: environment.password)

            let (manifest, checksums) = try await environment.contents(of: image)
            #expect(manifest.collectionName == collection.name)
            #expect(manifest.entries.count == files.count)
            for (relativePath, data) in files {
                let entry = try #require(manifest.entries.first { $0.targetPath.hasSuffix(relativePath) })
                #expect(entry.sha256 == Self.sha256(data))
                #expect(entry.size == Int64(data.count))
                #expect(checksums[entry.targetPath] == entry.sha256)
            }

            let record = try #require(try await environment.history.records(for: collection.id, limit: 10).first)
            #expect(record.outcome == .succeeded)
            #expect(record.fileCount == files.count)
            #expect(try await environment.attachedTestImages().isEmpty)
            #expect(try environment.items(in: environment.paths.temporaryImagesDirectory).isEmpty)
        }
    }

    @Test func cancellingInTheMiddleLeavesNothingBehind() async throws {
        try await IntegrationEnvironment.with { environment in
            // Enough data that copying takes a noticeable time: 64 files of 4 MiB.
            let chunk = Data(repeating: 0xA5, count: 4 * 1024 * 1024)
            var files: [String: Data] = [:]
            for index in 0..<64 { files["part-\(index).bin"] = chunk }
            let source = try environment.makeSource(files: files)
            let destination = try environment.makeDestination()
            let collection = environment.collection(source: source, destination: destination)

            var cancelledDuring: RunPhase?
            var outcome: RunOutcome?
            for await snapshot in environment.executor.run(RunRequest(collection: collection, trigger: .manual)) {
                if cancelledDuring == nil, snapshot.phase == .copying {
                    cancelledDuring = snapshot.phase
                    await environment.executor.cancel(collection.id)
                }
                if let finished = snapshot.outcome { outcome = finished }
            }

            #expect(cancelledDuring == .copying)
            #expect(outcome == .cancelled)
            #expect(try await environment.attachedTestImages().isEmpty)
            // No partial image, no staging folder, no sparse image at the destination or in the temporary folder.
            #expect(try environment.items(in: destination).isEmpty)
            #expect(try environment.items(in: environment.paths.temporaryImagesDirectory).isEmpty)
        }
    }

    @Test func continuousSparseBundleSynchronizesChanges() async throws {
        try await IntegrationEnvironment.with { environment in
            let source = try environment.makeSource(files: [
                "keep.txt": Data("unchanged".utf8),
                "change.txt": Data("version 1".utf8),
                "remove.txt": Data("goes away".utf8),
            ])
            let destination = try environment.makeDestination()
            let collection = environment.collection(
                source: source, destination: destination, mode: .continuousSparsebundle)
            let bundle = destination.appending(path: "\(collection.name).sparsebundle", directoryHint: .isDirectory)

            let first = await environment.run(collection)
            #expect(first.last?.outcome == .succeeded)
            #expect(FileManager.default.fileExists(atPath: bundle.path(percentEncoded: false)))

            try Data("version 2, longer".utf8).write(to: source.appending(path: "change.txt"))
            try FileManager.default.removeItem(at: source.appending(path: "remove.txt"))
            try Data("new".utf8).write(to: source.appending(path: "added.txt"))

            let second = await environment.run(collection)
            #expect(second.last?.outcome == .succeeded)
            #expect(second.contains { $0.phase == .synchronizing })

            let (manifest, checksums) = try await environment.contents(of: bundle)
            let names = Set(manifest.entries.map { ($0.targetPath as NSString).lastPathComponent })
            #expect(names == ["keep.txt", "change.txt", "added.txt"])
            let changed = try #require(manifest.entries.first { $0.targetPath.hasSuffix("change.txt") })
            #expect(changed.sha256 == Self.sha256(Data("version 2, longer".utf8)))
            for entry in manifest.entries {
                #expect(checksums[entry.targetPath] == entry.sha256)
            }
            #expect(try await environment.attachedTestImages().isEmpty)
        }
    }
}
