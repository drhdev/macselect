import Foundation
import MacselectModel
import MacselectPorts

/// Copies the resolved entries into a mounted image along the target tree (concept §7.3 step 5) and
/// collects the manifest entries. With a previous manifest it only copies changes and removes files that
/// are no longer part of the collection (continuous archive, concept §12.2).
struct ImageContentWriter: Sendable {
    struct Result: Sendable {
        /// Manifest entries of all files now in the image, sorted by target path.
        var entries: [ManifestEntry] = []
        /// Entries that could not be copied.
        var issues: [NodeIssue] = []
        var copiedFiles = 0
        var removedFiles = 0

        var totalBytes: Int64 { entries.reduce(0) { $0 + $1.size } }
    }

    let dependencies: RunDependencies
    let reporter: ProgressReporter

    /// Writes the content of a run into a mounted image.
    ///
    /// - Parameters:
    ///   - resolved: the resolved collection; only included entries are written.
    ///   - tree: the collection's target tree; its virtual folders are created even when empty.
    ///   - image: the mounted image.
    ///   - previous: manifest already in the image, `nil` for a new image.
    ///   - phase: `copying` or `synchronizing`.
    /// - Returns: the manifest entries, the skipped entries and the counts.
    /// - Throws: `cancelled`, or errors that stop the whole run (e.g. the image is full).
    func write(
        _ resolved: ResolvedCollection, tree: [TreeNode], into image: MountedImage, previous: Manifest?,
        phase: RunPhase
    ) async throws(MacselectError) -> Result {
        let root = image.mountPoint
        let included = resolved.includedEntries
        let files = included.filter { !$0.isDirectory }
        let previousEntries = Dictionary(
            (previous?.entries ?? []).map { ($0.targetPath, $0) }, uniquingKeysWith: { first, _ in first })

        var result = Result()
        var pending: [ResolvedEntry] = []
        for entry in files {
            if let old = previousEntries[entry.targetPath], Self.isUnchanged(entry, old),
                await dependencies.fileReader.itemExists(at: try ImageLayout.url(for: entry.targetPath, in: root))
            {
                result.entries.append(old)
            } else {
                pending.append(entry)
            }
        }

        reporter.begin(phase, totalBytes: pending.reduce(0) { $0 + $1.size }, totalFiles: pending.count)
        var folders = FolderCreator(fileWriter: dependencies.fileWriter, root: root)
        for entry in included where entry.isDirectory {
            try await folders.ensure(entry.targetPath)
        }
        // The resolver yields no entry for empty virtual folders, so they come from the tree.
        for path in Self.virtualFolderPaths(in: tree) where (try? ImageLayout.url(for: path, in: root)) != nil {
            try await folders.ensure(path)
        }

        var completedBytes: Int64 = 0
        var rootEntries: [ResolvedEntry] = []
        for entry in pending {
            if Task.isCancelled { throw .cancelled }
            if entry.status == .needsRoot {
                rootEntries.append(entry)
                continue
            }
            let target = try ImageLayout.url(for: entry.targetPath, in: root)
            if let parent = ImageLayout.parentPath(of: entry.targetPath) { try await folders.ensure(parent) }
            if previous != nil { try await dependencies.fileWriter.removeItem(at: target) }
            reporter.advance(
                completedBytes: completedBytes, completedFiles: result.copiedFiles, currentItem: entry.targetPath)
            if let manifestEntry = try await copy(entry, to: target, baseBytes: completedBytes, result: &result) {
                result.entries.append(manifestEntry)
                result.copiedFiles += 1
            }
            completedBytes += entry.size
            reporter.advance(completedBytes: completedBytes, completedFiles: result.copiedFiles)
        }

        try await copyRootEntries(rootEntries, into: image, folders: &folders, result: &result)

        if let previous {
            let expected = Set(files.map(\.targetPath))
            for old in previous.entries where !expected.contains(old.targetPath) {
                if Task.isCancelled { throw .cancelled }
                try await dependencies.fileWriter.removeItem(at: try ImageLayout.url(for: old.targetPath, in: root))
                result.removedFiles += 1
            }
        }
        result.entries.sort { $0.targetPath < $1.targetPath }
        return result
    }

    // MARK: - Copying

    /// Copies one file. Returns `nil` and records an issue when the source disappeared or became unreadable.
    private func copy(
        _ entry: ResolvedEntry, to target: URL, baseBytes: Int64, result: inout Result
    ) async throws(MacselectError) -> ManifestEntry? {
        let reporter = self.reporter
        do {
            let copied = try await dependencies.fileCopier.copyFile(from: entry.sourceURL, to: target) { bytes in
                reporter.advance(completedBytes: baseBytes + bytes)
            }
            return manifestEntry(for: entry, copied: copied)
        } catch {
            guard let status = Self.skippableStatus(for: error) else { throw error }
            result.issues.append(NodeIssue(nodeID: entry.nodeID, status: status, path: originalPath(of: entry)))
            try? await dependencies.fileWriter.removeItem(at: target)
            return nil
        }
    }

    /// Root-owned entries go through the privileged helper (concept §12.5). Without a usable helper they are
    /// skipped with a warning instead of failing the whole run.
    private func copyRootEntries(
        _ entries: [ResolvedEntry], into image: MountedImage, folders: inout FolderCreator, result: inout Result
    ) async throws(MacselectError) {
        guard !entries.isEmpty else { return }
        let skipped = entries.map {
            NodeIssue(nodeID: $0.nodeID, status: .needsRoot, path: originalPath(of: $0))
        }
        guard let helper = dependencies.privilegedFiles, case .installed = await helper.helperStatus() else {
            result.issues.append(contentsOf: skipped)
            return
        }
        for entry in entries {
            if let parent = ImageLayout.parentPath(of: entry.targetPath) { try await folders.ensure(parent) }
        }
        let items = entries.map { PrivilegedCopyItem(source: $0.sourceURL, targetPath: $0.targetPath) }
        do {
            let copies = try await helper.copy(items, into: image)
            for (entry, copied) in zip(entries, copies) {
                result.entries.append(manifestEntry(for: entry, copied: copied))
                result.copiedFiles += 1
            }
        } catch {
            switch error {
            case .helperNotInstalled, .helperRejected: result.issues.append(contentsOf: skipped)
            default: throw error
            }
        }
    }

    // MARK: - Helpers

    /// Target paths of all virtual folders in the tree, parents before children.
    static func virtualFolderPaths(in nodes: [TreeNode], prefix: String = "") -> [String] {
        var paths: [String] = []
        for case .folder(let folder) in nodes {
            let path = prefix.isEmpty ? folder.name : prefix + "/" + folder.name
            paths.append(path)
            paths.append(contentsOf: virtualFolderPaths(in: folder.children, prefix: path))
        }
        return paths
    }

    private func manifestEntry(for entry: ResolvedEntry, copied: CopyResult) -> ManifestEntry {
        ManifestEntry(
            targetPath: entry.targetPath, originalPath: originalPath(of: entry), size: copied.bytes,
            sha256: copied.sha256, modificationDate: entry.modificationDate)
    }

    private func originalPath(of entry: ResolvedEntry) -> String {
        HomeDirectoryPath.abbreviate(
            entry.sourceURL.path(percentEncoded: false),
            home: dependencies.paths.userHome.path(percentEncoded: false))
    }

    /// Same size and the same modification date (to the millisecond) as in the previous manifest.
    static func isUnchanged(_ entry: ResolvedEntry, _ old: ManifestEntry) -> Bool {
        guard entry.size == old.size, let current = entry.modificationDate, let before = old.modificationDate else {
            return false
        }
        return abs(current.timeIntervalSince(before)) < 0.001
    }

    /// Errors that skip a single entry instead of failing the run.
    static func skippableStatus(for error: MacselectError) -> EntryStatus? {
        switch error {
        case .sourceMissing: .missing
        case .accessDenied: .noAccess
        case .fullDiskAccessRequired: .needsFullDiskAccess
        default: nil
        }
    }
}

/// Creates folders inside the image once each.
private struct FolderCreator {
    let fileWriter: any FileWriting
    let root: URL
    private var created: Set<String> = []

    init(fileWriter: any FileWriting, root: URL) {
        self.fileWriter = fileWriter
        self.root = root
    }

    mutating func ensure(_ targetPath: String) async throws(MacselectError) {
        guard !created.contains(targetPath) else { return }
        try await fileWriter.createDirectory(
            at: try ImageLayout.url(for: targetPath, in: root, isDirectory: true), ownerOnly: false)
        var path: String? = targetPath
        while let current = path {
            created.insert(current)
            path = ImageLayout.parentPath(of: current)
        }
    }
}
