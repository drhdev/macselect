import Foundation
import MacselectHelperProtocol
import Synchronization

/// Accepts XPC connections that meet the caller requirement and exits the helper when it is idle.
final class HelperListenerDelegate: NSObject, NSXPCListenerDelegate, Sendable {
    /// Idle time before the helper exits; launchd starts it again on the next connection.
    static let idleTimeout: Duration = .seconds(30)

    private let configuration: HelperConfiguration
    private let callerRequirement: String?
    /// Open connections and a generation counter that cancels older idle timers.
    private let state = Mutex<(open: Int, generation: Int)>((0, 0))

    init(configuration: HelperConfiguration, callerRequirement: String?) {
        self.configuration = configuration
        self.callerRequirement = callerRequirement
        super.init()
        scheduleIdleExit()
    }

    // MARK: - NSXPCListenerDelegate

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard let callerRequirement else {
            MacselectHelper.logger.error("Refused a connection: no caller requirement")
            return false
        }
        // The listener already enforces the requirement; checking per connection again costs nothing.
        connection.setCodeSigningRequirement(callerRequirement)
        let callerUID = connection.effectiveUserIdentifier
        guard callerUID != 0 else {
            MacselectHelper.logger.error("Refused a connection from a root process")
            return false
        }
        connection.exportedInterface = HelperXPCInterface.make()
        connection.exportedObject = HelperService(configuration: configuration, callerUID: callerUID)
        connection.invalidationHandler = { [weak self] in self?.connectionEnded() }
        state.withLock { $0.open += 1 }
        connection.resume()
        return true
    }

    // MARK: - Idle exit

    private func connectionEnded() {
        let idle = state.withLock { current -> Bool in
            current.open = max(0, current.open - 1)
            return current.open == 0
        }
        if idle { scheduleIdleExit() }
    }

    /// One timer with tolerance, replaced by every new idle phase (CLAUDE.md 3a).
    private func scheduleIdleExit() {
        let generation = state.withLock { current -> Int in
            current.generation += 1
            return current.generation
        }
        Task(priority: .background) { [weak self] in
            try? await Task.sleep(for: Self.idleTimeout, tolerance: .seconds(5))
            guard let self else { return }
            let stillIdle = self.state.withLock { $0.open == 0 && $0.generation == generation }
            if stillIdle {
                MacselectHelper.logger.info("Idle, exiting")
                exit(EXIT_SUCCESS)
            }
        }
    }
}
