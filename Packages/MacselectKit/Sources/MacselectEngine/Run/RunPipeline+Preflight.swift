import Foundation
import MacselectModel
import MacselectPorts

// MARK: - Pre-check (concept §7.3 step 2)

extension RunPipeline {
    /// Room for file system overhead inside the sparse image. Sparse images only grow as needed.
    static let sparseImageReserve: Int64 = 64 * 1024 * 1024

    /// Makes every destination available. Unavailable destinations are recorded as failed; the run goes on
    /// with the others. Every prepared session is released by the cleanup chain.
    func prepareDestinations(_ tally: inout RunTally) async throws(MacselectError) -> [PreparedDestination] {
        var prepared: [PreparedDestination] = []
        for destination in collection.destinations {
            try checkCancellation()
            do {
                let session = try await dependencies.destinations.prepare(destination)
                await cleanup.push(.release(session))
                let name = await dependencies.destinations.displayName(of: destination)
                prepared.append(PreparedDestination(session: session, name: name))
            } catch {
                if error == .cancelled { throw error }
                tally.record(destination.id, .failed(error))
            }
        }
        return prepared
    }

    /// Keeps the destinations that have room for `requiredBytes` and respect their file system limits for
    /// an image called `fileName`.
    func destinationsWithRoom(
        _ prepared: [PreparedDestination], requiredBytes: Int64, fileName: String, tally: inout RunTally
    ) async -> [PreparedDestination] {
        var usable: [PreparedDestination] = []
        for item in prepared {
            var volume = item.session.volume
            if let available = try? await item.session.availableBytes() { volume.availableBytes = available }
            let problems = dependencies.constraints.problems(
                imageBytes: requiredBytes, volume: volume, destinationName: item.name, fileName: fileName)
            if let problem = problems.first {
                tally.record(item.id, .failed(problem))
            } else {
                usable.append(item)
            }
        }
        return usable
    }

    /// The local temporary folder needs room for the sparse image and the converted image.
    func checkTemporarySpace(estimate: Int64, fileName: String) async throws(MacselectError) {
        let volume = try await dependencies.volumes.volume(containing: dependencies.paths.temporaryRoot)
        let problems = dependencies.constraints.problems(
            imageBytes: 2 * estimate, volume: volume, destinationName: volume.name, fileName: fileName)
        if let problem = problems.first { throw problem }
    }

    /// Size of the temporary sparse image.
    static func sparseImageSize(estimate: Int64) -> Int64 {
        estimate + estimate / 5 + sparseImageReserve
    }

    /// Fast local destinations get the image built in place instead of in the temporary folder
    /// (concept §12.2). Network volumes and FAT/exFAT drives (usually slow sticks) do not.
    static func supportsDirectBuild(_ volume: VolumeInfo) -> Bool {
        guard !volume.isNetwork else { return false }
        return volume.fileSystem == .apfs || volume.fileSystem == .hfsPlus
    }

    // MARK: File names

    /// Renders the file name and avoids names that already exist at any destination.
    func imageFileName(for destinations: [PreparedDestination]) async -> String {
        var previous: String?
        for counter in 1...999 {
            let name = renderedFileName(counter: counter)
            if name == previous { break }
            previous = name
            if await !nameExists(name, at: destinations) { return name }
        }
        let base = previous.map { String($0.dropLast(4)) } ?? collection.name
        return "\(base)-\(runID.description.prefix(8)).dmg"
    }

    func renderedFileName(counter: Int) -> String {
        let context = FileNameContext(
            collectionName: collection.name, date: startedAt, counter: counter,
            hostName: dependencies.environment.hostName, timeZone: dependencies.clock.calendar.timeZone)
        let name = dependencies.fileNames.render(action.fileNameTemplate, context: context)
        return name.lowercased().hasSuffix(".dmg") ? name : name + ".dmg"
    }

    private func nameExists(_ name: String, at destinations: [PreparedDestination]) async -> Bool {
        for item in destinations {
            let folder = item.session.folder
            if await dependencies.fileReader.itemExists(at: folder.appending(path: name)) { return true }
            if await dependencies.fileReader.itemExists(at: folder.appending(path: name + ".partial")) { return true }
        }
        return false
    }
}
