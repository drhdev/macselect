import Foundation
import MacselectModel
import MacselectPorts

/// A destination prepared by `SystemDestinationResolver` for the duration of a run.
///
/// Besides the `DestinationSession` contract it offers the transfer steps of concept §7.3 (write as
/// `.partial`, verify, rename) and a guarded retention deletion (E21). All file access goes through the file
/// ports in `DestinationFileServices`.
public struct ManagedDestinationSession: DestinationSession {
    public let destination: Destination
    public let folder: URL
    public let volume: VolumeInfo
    private let files: DestinationFileServices
    private let releaseAction: SessionRelease

    init(
        destination: Destination, folder: URL, volume: VolumeInfo, files: DestinationFileServices,
        release: SessionRelease
    ) {
        self.destination = destination
        self.folder = folder
        self.volume = volume
        self.files = files
        self.releaseAction = release
    }

    // MARK: DestinationSession

    /// Free space of the destination volume right now.
    public func availableBytes() async throws(MacselectError) -> Int64 {
        try await files.volumes.volume(containing: folder).availableBytes
    }

    /// Files and packages (e.g. sparse bundles) directly in `folder`. `isMacselectImage` is `true` only when
    /// the marker attribute is set and the name is not a `.partial` transfer; matching the collection's naming
    /// scheme is up to the caller (`FileNameRenderer.matches`, E21).
    public func existingFiles() async throws(MacselectError) -> [DestinationFile] {
        var result: [DestinationFile] = []
        for item in try await files.reader.contentsOfDirectory(at: folder, includeHidden: false)
        where !item.isDirectory || item.isPackage {
            let isPartial = item.name.lowercased().hasSuffix(DestinationPath.partialSuffix)
            let isMarked = isPartial ? false : await hasMarker(item.url)
            result.append(
                DestinationFile(
                    url: item.url, name: item.name, size: item.size, creationDate: item.creationDate,
                    isMacselectImage: isMarked))
        }
        return result
    }

    /// Unmounts a share or drive macselect mounted, ejects the drive if configured. Safe to call more than once.
    public func release() async {
        await releaseAction.run()
    }

    // MARK: Space

    /// Throws `insufficientSpace` when fewer than `bytes` are free.
    public func ensureSpace(for bytes: Int64) async throws(MacselectError) {
        let available = try await availableBytes()
        if let missing = SpaceCheck.missingBytes(required: bytes, available: available) {
            throw .insufficientSpace(volume: volume.name, missingBytes: missing)
        }
    }

    // MARK: Transfer

    /// The temporary name of an image while it is copied.
    public func partialURL(for fileName: String) -> URL {
        folder.appending(path: fileName + DestinationPath.partialSuffix, directoryHint: .notDirectory)
    }

    /// Copies `image` to `folder` as `<fileName>.partial`, checks size and SHA-256 of the written file, sets
    /// `marker` (when given) and renames it to `fileName`. The `.partial` file is removed on every failure,
    /// including cancellation. An existing file with that name is only replaced when it is a macselect image.
    public func transferImage(
        at image: URL, as fileName: String, marker: Data?,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws(MacselectError) -> CopyResult {
        try DestinationPath.validateImageName(fileName)
        let partial = partialURL(for: fileName)
        let final = folder.appending(path: fileName, directoryHint: .notDirectory)
        if await files.reader.itemExists(at: final), !(await hasMarker(final)) {
            throw .writeFailed(
                path: final.path(percentEncoded: false), detail: "A file with this name already exists.")
        }
        try await files.writer.removeItem(at: partial)
        do throws(MacselectError) {
            let copy = try await files.copier.copyFile(from: image, to: partial, progress: progress)
            let written = try await files.reader.item(at: partial)
            let checksum = try await files.copier.sha256(of: partial)
            guard written.size == copy.bytes, checksum == copy.sha256 else {
                throw MacselectError.checksumMismatch(fileName: fileName)
            }
            if Task.isCancelled { throw MacselectError.cancelled }
            if let marker {
                try await files.writer.setExtendedAttribute(ImageMarker.attributeName, value: marker, at: partial)
            }
            if await files.reader.itemExists(at: final) {
                try await files.writer.removeItem(at: final)
            }
            try await files.writer.moveItem(from: partial, to: final)
            return copy
        } catch {
            try? await files.writer.removeItem(at: partial)
            throw error
        }
    }

    // MARK: Retention

    /// Deletes the given images, as chosen by `RetentionPlanning`. Files that are not direct children of
    /// `folder`, are `.partial` transfers or do not carry `ImageMarker.attributeName` on disk are skipped and
    /// never deleted. Returns the files that were deleted.
    public func deleteImages(_ candidates: [DestinationFile]) async throws(MacselectError) -> [DestinationFile] {
        let (accepted, refused) = RetentionGuard.partition(candidates, in: folder)
        for file in refused {
            destinationLogger.notice(
                "Retention skipped a file macselect did not create: \(file.url.path(percentEncoded: false), privacy: .private)"
            )
        }
        var deleted: [DestinationFile] = []
        for file in accepted {
            guard await hasMarker(file.url) else {
                destinationLogger.notice(
                    "Retention skipped a file without marker: \(file.url.path(percentEncoded: false), privacy: .private)"
                )
                continue
            }
            try await files.writer.removeItem(at: file.url)
            deleted.append(file)
        }
        return deleted
    }

    // MARK: Helpers

    /// Whether the marker attribute is set. Read errors count as "not marked", which is the safe side.
    private func hasMarker(_ url: URL) async -> Bool {
        (try? await files.writer.extendedAttribute(ImageMarker.attributeName, at: url)) != nil
    }
}

/// Pure space arithmetic.
enum SpaceCheck {
    /// The missing bytes, or `nil` when `available` covers `required`.
    static func missingBytes(required: Int64, available: Int64) -> Int64? {
        let missing = required - max(available, 0)
        return missing > 0 ? missing : nil
    }
}
