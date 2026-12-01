import Foundation
import MacselectModel
import ServiceManagement

/// Registration state of the helper as `SMAppService` reports it.
public enum HelperRegistrationStatus: Hashable, Sendable {
    case notRegistered
    case enabled
    case requiresApproval
    case notFound
}

/// Registering the bundled LaunchDaemon via `SMAppService.daemon`, as a seam for tests.
public protocol HelperServiceRegistering: Sendable {
    func status() -> HelperRegistrationStatus
    /// Registers the daemon; the user may still have to approve it in System Settings.
    func register() throws(MacselectError)
    func unregister() async throws(MacselectError)
}

/// The real registration through `SMAppService.daemon(plistName:)`.
///
/// The plist is the one the build copies to `Contents/Library/LaunchDaemons/` (E14). The alternative
/// installation path is `scripts/helper-install.sh`; which one becomes the default is decided in test T3.
public struct SMAppServiceRegistrar: HelperServiceRegistering {
    private let plistName: String

    /// Creates the registrar.
    /// - Parameter plistName: `HelperConfiguration.launchDaemonPlistName`.
    public init(plistName: String) {
        self.plistName = plistName
    }

    public func status() -> HelperRegistrationStatus {
        switch SMAppService.daemon(plistName: plistName).status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notFound: .notFound
        case .notRegistered: .notRegistered
        @unknown default: .notFound
        }
    }

    public func register() throws(MacselectError) {
        let service = SMAppService.daemon(plistName: plistName)
        do {
            try service.register()
        } catch {
            // A new daemon has to be allowed under System Settings → General → Login Items first.
            if service.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
                return
            }
            throw .loginItemFailed(detail: (error as NSError).localizedDescription)
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    public func unregister() async throws(MacselectError) {
        let service = SMAppService.daemon(plistName: plistName)
        guard service.status != .notRegistered, service.status != .notFound else { return }
        do {
            try await service.unregister()
        } catch {
            throw .loginItemFailed(detail: (error as NSError).localizedDescription)
        }
    }
}
