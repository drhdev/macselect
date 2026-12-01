import Foundation
import MacselectModel
import MacselectPorts

// MARK: - Transfer and retention (concept §7.3 steps 8–9)

extension RunPipeline {
    /// Copies the image to every destination as `name.partial`, compares size and checksum and renames it.
    /// A failing destination is recorded; the others are still written.
    func transfer(
        _ built: BuiltImage, fileName: String, to destinations: [PreparedDestination], tally: inout RunTally
    ) async throws(MacselectError) {
        for target in destinations {
            do {
                try await transfer(built, fileName: fileName, to: target)
                tally.record(target.id, .written(fileName: fileName, bytes: built.bytes))
            } catch {
                if error == .cancelled || Task.isCancelled { throw .cancelled }
                tally.record(target.id, .failed(error))
                continue
            }
            await applyRetention(at: target, newFile: fileName)
        }
    }

    private func transfer(_ built: BuiltImage, fileName: String, to target: PreparedDestination)
        async throws(MacselectError)
    {
        try checkCancellation()
        reporter.begin(.transferring, totalBytes: built.bytes, totalFiles: 1, destination: target.id)
        let folder = target.session.folder
        let partial = folder.appending(path: fileName + ".partial")
        let partialStep = await cleanup.push(.removeItem(partial))
        let reporter = self.reporter
        let copied = try await dependencies.fileCopier.copyFile(from: built.url, to: partial) { bytes in
            reporter.advance(completedBytes: bytes)
        }
        let written = try await dependencies.fileCopier.sha256(of: partial)
        guard copied.bytes == built.bytes, written == copied.sha256 else {
            throw .checksumMismatch(fileName: fileName)
        }
        try await dependencies.fileWriter.setExtendedAttribute(
            ImageMarker.attributeName, value: markerValue, at: partial)
        try await dependencies.fileWriter.moveItem(from: partial, to: folder.appending(path: fileName))
        await cleanup.discard(partialStep)
        reporter.advance(completedBytes: built.bytes, completedFiles: 1)
    }

    /// Deletes older images according to the destination's retention. Only files that carry the macselect
    /// marker and match this collection's naming scheme are ever deleted (E21). Problems are logged and do
    /// not fail the run, the new image is already safe.
    func applyRetention(at target: PreparedDestination, newFile: String) async {
        reporter.begin(.applyingRetention, destination: target.id)
        do {
            let existing = try await target.session.existingFiles()
            let doomed = dependencies.retention.filesToDelete(
                existing: existing, newFile: newFile, retention: target.session.destination.retention)
            for file in doomed where isOwnImage(file) && file.name != newFile {
                try await dependencies.fileWriter.removeItem(at: file.url)
            }
        } catch {
            Self.logger.error("Retention failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// A DMG this collection created: the marker is set and the name fits the template (E21), so
    /// collections sharing a folder never delete each other's images.
    func isOwnImage(_ file: DestinationFile) -> Bool {
        guard file.isMacselectImage else { return false }
        // `renderedFileName` appends `.dmg` to templates without it; match against the same form.
        let template = action.fileNameTemplate
        let effective = template.lowercased().hasSuffix(".dmg") ? template : template + ".dmg"
        return dependencies.fileNames.matches(
            file.name, template: effective, collectionName: collection.name,
            hostName: dependencies.environment.hostName)
    }
}
