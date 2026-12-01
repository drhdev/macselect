import Foundation
import MacselectModel
import MacselectPorts

// MARK: - New image per run (concept §7.3 steps 3–7)

extension RunPipeline {
    /// A finished, verified image in its work folder.
    struct BuiltImage: Sendable {
        let url: URL
        let bytes: Int64
    }

    func runNewImage(
        resolved: ResolvedCollection, password: SecretData, stamp: PasswordStamp, estimate: Int64,
        destinations prepared: [PreparedDestination], tally: inout RunTally
    ) async throws(MacselectError) {
        let direct = prepared.count == 1 && Self.supportsDirectBuild(prepared[0].session.volume)
        // The name comes first so that limit problems name the image that would not fit.
        let fileName = await imageFileName(for: prepared)
        // Building in place needs room for the sparse image and the final image at the destination.
        let usable = await destinationsWithRoom(
            prepared, requiredBytes: direct ? 2 * estimate : estimate, fileName: fileName, tally: &tally)
        guard !usable.isEmpty else {
            throw tally.firstDestinationError ?? .destinationUnreachable(name: collection.name)
        }
        if !direct { try await checkTemporarySpace(estimate: estimate, fileName: fileName) }

        if direct, let target = usable.first {
            try await buildInPlace(
                resolved: resolved, password: password, stamp: stamp, estimate: estimate, fileName: fileName,
                at: target, tally: &tally)
        } else {
            let built = try await buildInTemporaryFolder(
                resolved: resolved, password: password, stamp: stamp, estimate: estimate, fileName: fileName,
                tally: &tally)
            try await transfer(built, fileName: fileName, to: usable, tally: &tally)
        }
    }

    /// Builds the image in the local temporary folder; the folder is removed by the cleanup chain.
    func buildInTemporaryFolder(
        resolved: ResolvedCollection, password: SecretData, stamp: PasswordStamp, estimate: Int64,
        fileName: String, tally: inout RunTally
    ) async throws(MacselectError) -> BuiltImage {
        let work = dependencies.paths.temporaryImagesDirectory.appending(
            path: runID.description, directoryHint: .isDirectory)
        await cleanup.push(.removeItem(work))
        try await dependencies.fileWriter.createDirectory(at: work, ownerOnly: true)
        return try await buildImage(
            resolved: resolved, password: password, stamp: stamp, estimate: estimate, workFolder: work,
            outputName: fileName, tally: &tally)
    }

    /// Builds the image in a hidden `.partial` staging folder next to its final place and moves it there.
    /// Inside the staging folder the image keeps its `.dmg` name, because `hdiutil convert` appends `.dmg`
    /// to targets without that extension.
    private func buildInPlace(
        resolved: ResolvedCollection, password: SecretData, stamp: PasswordStamp, estimate: Int64,
        fileName: String, at target: PreparedDestination, tally: inout RunTally
    ) async throws(MacselectError) {
        let folder = target.session.folder
        let staging = folder.appending(path: ".macselect-\(runID).partial", directoryHint: .isDirectory)
        await cleanup.push(.removeItem(staging))
        try await dependencies.fileWriter.createDirectory(at: staging, ownerOnly: true)
        let built = try await buildImage(
            resolved: resolved, password: password, stamp: stamp, estimate: estimate, workFolder: staging,
            outputName: fileName, tally: &tally)

        reporter.begin(.transferring, totalBytes: built.bytes, totalFiles: 1, destination: target.id)
        try await dependencies.fileWriter.setExtendedAttribute(
            ImageMarker.attributeName, value: markerValue, at: built.url)
        try await dependencies.fileWriter.moveItem(from: built.url, to: folder.appending(path: fileName))
        reporter.advance(completedBytes: built.bytes, completedFiles: 1)
        tally.record(target.id, .written(fileName: fileName, bytes: built.bytes))
        await applyRetention(at: target, newFile: fileName)
    }

    /// Creates, fills, converts and verifies an image inside `workFolder`.
    func buildImage(
        resolved: ResolvedCollection, password: SecretData, stamp: PasswordStamp, estimate: Int64,
        workFolder: URL, outputName: String, tally: inout RunTally
    ) async throws(MacselectError) -> BuiltImage {
        let images = dependencies.images
        reporter.begin(.creatingImage)
        let sparse = workFolder.appending(path: "\(runID).sparseimage")
        await cleanup.push(.removeItem(sparse))
        let created = try await images.create(
            CreateImageRequest(
                url: sparse, volumeName: collection.name, sizeBytes: Self.sparseImageSize(estimate: estimate),
                format: .sparseImage, lowPriority: lowPriority),
            password: password)
        if created != sparse { await cleanup.push(.removeItem(created)) }
        try checkCancellation()

        reporter.begin(.mounting)
        let mounted = try await images.attach(created, password: password)
        let detachStep = await cleanup.push(.detach(mounted))

        let content = try await contentWriter().write(
            resolved, tree: collection.tree, into: mounted, previous: nil, phase: .copying)
        tally.addSkipped(content.issues)
        tally.fileCount = content.entries.count
        tally.totalBytes = content.totalBytes

        reporter.begin(.writingManifest)
        let manifest = manifest(entries: content.entries, stamp: stamp)
        try await ManifestStore(fileWriter: dependencies.fileWriter).write(manifest, into: mounted.mountPoint)

        reporter.begin(.unmounting)
        try await images.detach(mounted, force: false)
        await cleanup.discard(detachStep)
        try checkCancellation()

        reporter.begin(.converting)
        let output = workFolder.appending(path: outputName)
        await cleanup.push(.removeItem(output))
        let format = CompressionPolicy.format(for: action.compression, entries: resolved.includedEntries)
        let final = try await images.convert(
            ConvertImageRequest(source: created, destination: output, format: format, lowPriority: lowPriority),
            password: password)
        if final != output { await cleanup.push(.removeItem(final)) }
        // The sparse image is no longer needed; free its space before transferring.
        try await dependencies.fileWriter.removeItem(at: created)
        try checkCancellation()

        reporter.begin(.verifying)
        try await verify(final, manifest: manifest, password: password)
        let bytes = try await dependencies.fileReader.item(at: final).size
        return BuiltImage(url: final, bytes: bytes)
    }

    /// `hdiutil verify`, and for `full` additionally every checksum of the manifest (concept §7.3 step 7).
    private func verify(_ image: URL, manifest: Manifest, password: SecretData) async throws(MacselectError) {
        guard action.verification != .off else { return }
        try await dependencies.images.verify(image, password: password)
        guard action.verification == .full else { return }

        let mounted = try await dependencies.images.attach(image, password: password)
        let detachStep = await cleanup.push(.detach(mounted))
        let totalBytes = manifest.entries.reduce(Int64(0)) { $0 + $1.size }
        reporter.begin(.verifying, totalBytes: totalBytes, totalFiles: manifest.entries.count)
        var checkedBytes: Int64 = 0
        for (index, entry) in manifest.entries.enumerated() {
            try checkCancellation()
            let url = try ImageLayout.url(for: entry.targetPath, in: mounted.mountPoint)
            let checksum: String
            do {
                checksum = try await dependencies.fileCopier.sha256(of: url)
            } catch {
                if error == .cancelled { throw error }
                throw .checksumMismatch(fileName: entry.targetPath)
            }
            guard checksum == entry.sha256 else { throw .checksumMismatch(fileName: entry.targetPath) }
            checkedBytes += entry.size
            reporter.advance(completedBytes: checkedBytes, completedFiles: index + 1, currentItem: entry.targetPath)
        }
        try await dependencies.images.detach(mounted, force: false)
        await cleanup.discard(detachStep)
    }
}
