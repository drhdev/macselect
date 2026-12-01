import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport

@testable import MacselectEngine

/// Forwards to the in-memory file system and records what the pipeline did. Copies can be held back (to
/// cancel a run in the middle or queue a second one) and checksums corrupted (to test transfer checks).
actor ObservedFileOperations: FileWriting, FileCopying {
    let fileSystem: InMemoryFileSystem
    private(set) var writtenFiles: [String: Data] = [:]
    private(set) var createdDirectories: [String] = []
    private(set) var copiedTargets: [String] = []
    private(set) var removedPaths: [String] = []
    private(set) var startedCopies = 0
    private var corruptedPathFragment: String?
    private var holdsCopies = false

    init(fileSystem: InMemoryFileSystem) {
        self.fileSystem = fileSystem
    }

    /// Copies wait until `releaseCopies()` or until their task is cancelled.
    func holdCopies() { holdsCopies = true }

    func releaseCopies() { holdsCopies = false }

    func corruptChecksums(ofPathsContaining fragment: String) { corruptedPathFragment = fragment }

    /// Waits until at least `count` copies have started. Gives up after about five seconds.
    func waitForCopies(_ count: Int = 1) async {
        for _ in 0..<1000 where startedCopies < count {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    /// The decoded manifest written at `path`.
    func manifest(at path: String) -> Manifest? {
        writtenFiles[path].flatMap { try? ManifestCoding.decode($0) }
    }

    // MARK: FileWriting

    func createDirectory(at url: URL, ownerOnly: Bool) async throws(MacselectError) {
        try await fileSystem.createDirectory(at: url, ownerOnly: ownerOnly)
        createdDirectories.append(url.path(percentEncoded: false))
    }

    func write(_ data: Data, to url: URL, ownerOnly: Bool) async throws(MacselectError) {
        try await fileSystem.write(data, to: url, ownerOnly: ownerOnly)
        writtenFiles[url.path(percentEncoded: false)] = data
    }

    func readData(at url: URL) async throws(MacselectError) -> Data {
        try await fileSystem.readData(at: url)
    }

    func appendLine(_ line: Data, to url: URL) async throws(MacselectError) {
        try await fileSystem.appendLine(line, to: url)
    }

    func moveItem(from source: URL, to destination: URL) async throws(MacselectError) {
        try await fileSystem.moveItem(from: source, to: destination)
    }

    func removeItem(at url: URL) async throws(MacselectError) {
        removedPaths.append(url.path(percentEncoded: false))
        try await fileSystem.removeItem(at: url)
    }

    func setExtendedAttribute(_ name: String, value: Data, at url: URL) async throws(MacselectError) {
        try await fileSystem.setExtendedAttribute(name, value: value, at: url)
    }

    func extendedAttribute(_ name: String, at url: URL) async throws(MacselectError) -> Data? {
        try await fileSystem.extendedAttribute(name, at: url)
    }

    // MARK: FileCopying

    func copyFile(
        from source: URL, to destination: URL, progress: @escaping @Sendable (Int64) -> Void
    ) async throws(MacselectError) -> CopyResult {
        startedCopies += 1
        while holdsCopies {
            do {
                try await Task.sleep(for: .milliseconds(5))
            } catch {
                throw .cancelled
            }
        }
        let result = try await fileSystem.copyFile(from: source, to: destination, progress: progress)
        copiedTargets.append(destination.path(percentEncoded: false))
        return result
    }

    func sha256(of url: URL) async throws(MacselectError) -> String {
        let hash = try await fileSystem.sha256(of: url)
        if let fragment = corruptedPathFragment, url.path(percentEncoded: false).contains(fragment) {
            return "corrupted"
        }
        return hash
    }
}
