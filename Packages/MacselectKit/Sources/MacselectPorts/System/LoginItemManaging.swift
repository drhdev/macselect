import MacselectModel

public enum LoginItemStatus: Hashable, Sendable {
    case enabled
    case notRegistered
    /// Waiting for approval in System Settings → General → Login Items.
    case requiresApproval
    case notFound
}

/// The app as a login item via `SMAppService.mainApp`. Registers only on an explicit user action.
/// Implemented by B3.
public protocol LoginItemManaging: Sendable {
    func status() async -> LoginItemStatus
    func register() async throws(MacselectError)
    func unregister() async throws(MacselectError)
}
