import Foundation
import MacselectModel
import MacselectPorts
import os

/// One run of a collection (concept §7.3): resolve → pre-check → image → destinations → retention → clean up.
///
/// The steps live in extensions: `+Preflight`, `+NewImage`, `+Transfer`, `+Continuous`.
struct RunPipeline: Sendable {
    /// A destination that was made available for this run.
    struct PreparedDestination: Sendable {
        let session: any DestinationSession
        let name: String

        var id: DestinationID { session.destination.id }
    }

    static let logger = Logger(subsystem: "local.macselect", category: "run")

    let request: RunRequest
    let runID: RunID
    let startedAt: Date
    let dependencies: RunDependencies
    let reporter: ProgressReporter
    let cleanup: RunCleanup

    var collection: BackupCollection { request.collection }
    var action: Action { request.collection.action }
    /// Runs the user did not start create images with low priority (CLAUDE.md 3a).
    var lowPriority: Bool { !request.isUserInitiated }

    /// Runs all steps and always cleans up. Never throws: the outcome is in the returned record.
    func execute() async -> RunRecord {
        var tally = RunTally()
        var outcome: RunOutcome
        do {
            try await perform(&tally)
            outcome = tally.successOutcome
        } catch {
            outcome = (error == .cancelled || Task.isCancelled) ? .cancelled : .failed(error)
        }
        if case .failed(let error) = outcome {
            Self.logger.error("Run of a collection failed: \(String(describing: error), privacy: .public)")
        }

        reporter.begin(.cleaningUp)
        let record = RunRecord(
            id: runID, collectionID: collection.id, trigger: request.trigger, startedAt: startedAt,
            finishedAt: dependencies.clock.now, outcome: outcome, fileCount: tally.fileCount,
            totalBytes: tally.totalBytes, destinations: tally.destinations, issues: tally.issues,
            password: tally.password)
        // Cleanup and history run in a task of their own so that cancellation of the run cannot stop them.
        let failed = outcome != .succeeded && outcome != .succeededWithWarnings
        let cleanup = self.cleanup
        let history = dependencies.history
        await Task.detached(priority: .utility) {
            await cleanup.performAll(failed: failed)
            do {
                try await history.append(record)
            } catch {
                Self.logger.error("Could not write the run history: \(String(describing: error), privacy: .public)")
            }
        }.value
        return record
    }

    private func perform(_ tally: inout RunTally) async throws(MacselectError) {
        // Checked before anything else: without a destination there is nothing to resolve or build.
        guard !collection.destinations.isEmpty else { throw .noDestinations(collectionName: collection.name) }
        reporter.begin(.resolving)
        let resolved = try await dependencies.resolver.resolve(collection)
        tally.issues = resolved.issues
        try checkCancellation()

        reporter.begin(.preflight)
        let (password, stamp) = try await runPassword()
        tally.password = stamp
        if let problem = dependencies.fileNames.validate(action.fileNameTemplate) { throw problem }
        let estimate = dependencies.constraints.estimatedImageBytes(for: resolved, action: action)
        let prepared = try await prepareDestinations(&tally)
        try checkCancellation()

        switch action.mode {
        case .newImageEachRun:
            try await runNewImage(
                resolved: resolved, password: password, stamp: stamp, estimate: estimate, destinations: prepared,
                tally: &tally)
        case .continuousSparsebundle:
            try await runContinuous(
                resolved: resolved, password: password, stamp: stamp, estimate: estimate, destinations: prepared,
                tally: &tally)
        }
        guard tally.hasWrittenDestination else {
            throw tally.firstDestinationError ?? .destinationUnreachable(name: collection.name)
        }
    }

    // MARK: - Password

    /// The password of this run: entered for the run, or from the keychain (concept §12.3).
    func runPassword() async throws(MacselectError) -> (SecretData, PasswordStamp) {
        let ref = action.password
        let version: Int
        switch ref {
        case .default: version = try await dependencies.settings.load().defaultPasswordVersion
        // The model has no version for own collection passwords yet (open point in the B1 report).
        case .collection: version = 0
        }
        let stamp = PasswordStamp(ref: ref, version: version)
        if let entered = request.password, !entered.isEmpty { return (entered, stamp) }
        if action.askPasswordEachRun { throw .passwordMissing }
        guard let stored = try await dependencies.secrets.secret(for: .imagePassword(ref, version: version)),
            !stored.isEmpty
        else { throw .passwordMissing }
        return (stored, stamp)
    }

    // MARK: - Helpers

    func checkCancellation() throws(MacselectError) {
        if Task.isCancelled { throw .cancelled }
    }

    /// Value of the marker attribute that identifies images macselect created (retention, concept §7.3 step 9).
    var markerValue: Data { Data(collection.id.description.utf8) }

    /// Builds the manifest for the image content of this run.
    func manifest(entries: [ManifestEntry], stamp: PasswordStamp) -> Manifest {
        Manifest(
            collectionID: collection.id, collectionName: collection.name, runID: runID, createdAt: startedAt,
            hostName: dependencies.environment.hostName, appVersion: dependencies.environment.appVersion,
            password: stamp, entries: entries)
    }

    func contentWriter() -> ImageContentWriter {
        ImageContentWriter(dependencies: dependencies, reporter: reporter)
    }
}
