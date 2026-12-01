import Foundation
import MacselectModel
import MacselectPorts
import os

/// The cleanup chain of one run. Every step that creates something registers how to undo it **before**
/// creating it; steps whose result is kept are discarded again. At the end the remaining steps run in
/// reverse order, after success, failure and cancellation alike, so nothing is left behind.
actor RunCleanup {
    enum Step: Sendable {
        /// Removes a temporary file or folder; missing items are fine.
        case removeItem(URL)
        /// Detaches a mounted image.
        case detach(MountedImage)
        /// Releases a destination (unmounts shares macselect mounted, ejects drives if configured).
        case release(any DestinationSession)
    }

    struct Token: Hashable, Sendable {
        fileprivate let rawValue: Int
    }

    private static let logger = Logger(subsystem: "local.macselect", category: "run")

    private let images: any DiskImageServicing
    private let fileWriter: any FileWriting
    private var steps: [(token: Token, step: Step)] = []
    private var nextToken = 0

    init(images: any DiskImageServicing, fileWriter: any FileWriting) {
        self.images = images
        self.fileWriter = fileWriter
    }

    /// Number of registered steps, for tests.
    var pendingCount: Int { steps.count }

    /// Registers an undo step.
    @discardableResult
    func push(_ step: Step) -> Token {
        nextToken += 1
        let token = Token(rawValue: nextToken)
        steps.append((token, step))
        return token
    }

    /// Forgets a step because its result is kept or it was already undone.
    func discard(_ token: Token) {
        steps.removeAll { $0.token == token }
    }

    /// Runs all remaining steps in reverse order. Never throws; problems are logged.
    /// Must be called from a task that is not cancelled (the pipeline uses a detached task).
    /// - Parameter failed: detaches forcefully when the run did not succeed.
    func performAll(failed: Bool) async {
        let pending = steps.reversed()
        steps.removeAll()
        for (_, step) in pending {
            await perform(step, force: failed)
        }
    }

    private func perform(_ step: Step, force: Bool) async {
        switch step {
        case .removeItem(let url):
            do {
                try await fileWriter.removeItem(at: url)
            } catch {
                Self.logger.error(
                    "Cleanup could not remove \(url.path(percentEncoded: false), privacy: .private): \(String(describing: error), privacy: .public)"
                )
            }
        case .detach(let mounted):
            do {
                try await images.detach(mounted, force: force)
            } catch {
                do {
                    try await images.detach(mounted, force: true)
                } catch {
                    Self.logger.error(
                        "Cleanup could not detach \(mounted.devicePath, privacy: .public): \(String(describing: error), privacy: .public)"
                    )
                }
            }
        case .release(let session):
            await session.release()
        }
    }
}
