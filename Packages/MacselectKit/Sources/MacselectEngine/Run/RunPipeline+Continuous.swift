import Foundation
import MacselectModel
import MacselectPorts

// MARK: - Continuous encrypted archive (concept §12.2)

extension RunPipeline {
    /// Largest size a new sparse bundle may grow to. Bundles take only the space their content needs.
    static let minimumBundleSize: Int64 = 100_000_000_000

    /// Mounts the sparse bundle at each destination, synchronizes the differences and optionally writes an
    /// additional full DMG every N weeks.
    func runContinuous(
        resolved: ResolvedCollection, password: SecretData, stamp: PasswordStamp, estimate: Int64,
        destinations prepared: [PreparedDestination], tally: inout RunTally
    ) async throws(MacselectError) {
        let bundleName = bundleFileName()
        var synchronized: [PreparedDestination] = []
        for target in prepared {
            do {
                let bytes = try await synchronize(
                    resolved: resolved, password: password, stamp: stamp, estimate: estimate,
                    bundleName: bundleName, at: target, tally: &tally)
                tally.record(target.id, .written(fileName: bundleName, bytes: bytes))
                synchronized.append(target)
            } catch {
                if error == .cancelled || Task.isCancelled { throw .cancelled }
                tally.record(target.id, .failed(error))
            }
        }
        guard let weeks = action.fullImageEveryWeeks, weeks > 0, !synchronized.isEmpty else { return }
        let due = await destinationsDueForFullImage(synchronized, weeks: weeks)
        guard !due.isEmpty else { return }
        do {
            let fileName = await imageFileName(for: due)
            try await checkTemporarySpace(estimate: estimate, fileName: fileName)
            let built = try await buildInTemporaryFolder(
                resolved: resolved, password: password, stamp: stamp, estimate: estimate, fileName: fileName,
                tally: &tally)
            try await transfer(built, fileName: fileName, to: due, tally: &tally)
        } catch {
            if error == .cancelled || Task.isCancelled { throw .cancelled }
            for target in due { tally.record(target.id, .failed(error)) }
        }
    }

    /// The bundle name stays the same for every run, so it is rendered from the collection name only.
    func bundleFileName() -> String {
        let context = FileNameContext(
            collectionName: collection.name, date: startedAt, counter: 1,
            hostName: dependencies.environment.hostName, timeZone: dependencies.clock.calendar.timeZone)
        return dependencies.fileNames.render("{collection}.sparsebundle", context: context)
    }

    /// Synchronizes one destination's bundle. Returns the bytes now in the archive.
    private func synchronize(
        resolved: ResolvedCollection, password: SecretData, stamp: PasswordStamp, estimate: Int64,
        bundleName: String, at target: PreparedDestination, tally: inout RunTally
    ) async throws(MacselectError) -> Int64 {
        let images = dependencies.images
        let bundle = target.session.folder.appending(path: bundleName, directoryHint: .isDirectory)
        var createdStep: RunCleanup.Token?
        if await !dependencies.fileReader.itemExists(at: bundle) {
            let available = (try? await target.session.availableBytes()) ?? target.session.volume.availableBytes
            guard available >= estimate else {
                throw .insufficientSpace(volume: target.name, missingBytes: estimate - available)
            }
            reporter.begin(.creatingImage, destination: target.id)
            // A bundle created by this run is removed again if the run does not finish.
            createdStep = await cleanup.push(.removeItem(bundle))
            _ = try await images.create(
                CreateImageRequest(
                    url: bundle, volumeName: collection.name, sizeBytes: max(4 * estimate, Self.minimumBundleSize),
                    format: .sparseBundle, lowPriority: lowPriority),
                password: password)
        }

        reporter.begin(.mounting, destination: target.id)
        let mounted = try await attachBundle(bundle, password: password, stamp: stamp)
        let detachStep = await cleanup.push(.detach(mounted))
        let store = ManifestStore(fileWriter: dependencies.fileWriter)
        let previous = await store.read(in: mounted.mountPoint)
        let content = try await contentWriter().write(
            resolved, tree: collection.tree, into: mounted, previous: previous, phase: .synchronizing)
        if tally.fileCount == 0 {
            tally.addSkipped(content.issues)
            tally.fileCount = content.entries.count
            tally.totalBytes = content.totalBytes
        }

        reporter.begin(.writingManifest, destination: target.id)
        try await store.write(manifest(entries: content.entries, stamp: stamp), into: mounted.mountPoint)

        reporter.begin(.unmounting, destination: target.id)
        try await images.detach(mounted, force: false)
        await cleanup.discard(detachStep)
        if let createdStep {
            // Every finished image carries the marker (E21), the archive included.
            try await dependencies.fileWriter.setExtendedAttribute(
                ImageMarker.attributeName, value: markerValue, at: bundle)
            await cleanup.discard(createdStep)
        }

        if content.removedFiles > 0 {
            do {
                try await images.compact(bundle, password: password)
            } catch {
                Self.logger.error("Compacting the archive failed: \(String(describing: error), privacy: .public)")
            }
        }
        return content.totalBytes
    }

    /// Attaches the bundle. If the password changed since the last run, the bundle is switched to the new
    /// password with `hdiutil chpass` (concept §12.3) and attached again.
    private func attachBundle(_ bundle: URL, password: SecretData, stamp: PasswordStamp)
        async throws(MacselectError) -> MountedImage
    {
        do {
            return try await dependencies.images.attach(bundle, password: password)
        } catch {
            guard error == .passwordIncorrect,
                let last = try await dependencies.history.lastSuccessfulRun(for: collection.id),
                last.password != stamp,
                let old = try await dependencies.secrets.secret(
                    for: .imagePassword(last.password.ref, version: last.password.version))
            else { throw error }
            try await dependencies.images.changePassword(of: bundle, from: old, to: password)
            return try await dependencies.images.attach(bundle, password: password)
        }
    }

    /// Destinations without a macselect DMG younger than `weeks` weeks.
    private func destinationsDueForFullImage(_ targets: [PreparedDestination], weeks: Int) async
        -> [PreparedDestination]
    {
        let calendar = dependencies.clock.calendar
        guard let threshold = calendar.date(byAdding: .day, value: -7 * weeks, to: startedAt) else { return [] }
        var due: [PreparedDestination] = []
        for target in targets {
            let files = (try? await target.session.existingFiles()) ?? []
            let hasRecent = files.contains { file in
                isOwnImage(file)
                    && (file.creationDate ?? .distantPast) >= threshold
            }
            if !hasRecent { due.append(target) }
        }
        return due
    }
}
