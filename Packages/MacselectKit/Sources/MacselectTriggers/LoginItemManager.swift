import MacselectModel
import MacselectPorts
import ServiceManagement
import os

/// The app as a login item via `SMAppService.mainApp` (concept §7.6).
///
/// Nothing is registered on its own: `register()` and `unregister()` are called only on an explicit user
/// action, e.g. the toggle in the settings.
public struct LoginItemManager: LoginItemManaging {
    private static let logger = Logger(subsystem: "local.macselect", category: "Triggers")

    public init() {}

    /// The current registration state of the main app.
    public func status() async -> LoginItemStatus {
        LoginItemStatus(serviceStatus: SMAppService.mainApp.status)
    }

    /// Registers the app as a login item. May end in `requiresApproval` until the user approves it in
    /// System Settings → General → Login Items.
    public func register() async throws(MacselectError) {
        do {
            try SMAppService.mainApp.register()
            Self.logger.info("Login item registered")
        } catch {
            Self.logger.error("Login item registration failed: \(error.localizedDescription, privacy: .public)")
            throw .loginItemFailed(detail: error.localizedDescription)
        }
    }

    /// Removes the app from the login items.
    public func unregister() async throws(MacselectError) {
        do {
            try await SMAppService.mainApp.unregister()
            Self.logger.info("Login item unregistered")
        } catch {
            Self.logger.error("Login item removal failed: \(error.localizedDescription, privacy: .public)")
            throw .loginItemFailed(detail: error.localizedDescription)
        }
    }
}

extension LoginItemStatus {
    /// Maps the ServiceManagement status; unknown future states count as `notFound`.
    init(serviceStatus: SMAppService.Status) {
        switch serviceStatus {
        case .enabled: self = .enabled
        case .notRegistered: self = .notRegistered
        case .requiresApproval: self = .requiresApproval
        case .notFound: self = .notFound
        @unknown default: self = .notFound
        }
    }
}
