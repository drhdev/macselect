import AppKit

/// Shows the Dock icon only while a regular window is open (HIG for menu bar apps): `.regular` while a window
/// is visible or minimized, `.accessory` when the last one closed, so the menu bar item stays alone.
///
/// Event-driven: reacts to window notifications only, no polling (CLAUDE.md 3a).
final class ActivationPolicyController {
    private var observers: [any NSObjectProtocol] = []

    /// Starts observing window changes.
    func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        let updates: [Notification.Name] = [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification]
        for name in updates {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.update(closing: nil) }
                })
        }
        observers.append(
            center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) {
                [weak self] notification in
                let closing = (notification.object as? NSWindow).map(ObjectIdentifier.init)
                MainActor.assumeIsolated { self?.update(closing: closing) }
            })
    }

    /// Ends the observation.
    func stop() {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
    }

    private func update(closing: ObjectIdentifier?) {
        let application = NSApplication.shared
        let hasRegularWindow = application.windows.contains { window in
            ObjectIdentifier(window) != closing && Self.isRegular(window)
        }
        let policy: NSApplication.ActivationPolicy = hasRegularWindow ? .regular : .accessory
        guard application.activationPolicy() != policy else { return }
        application.setActivationPolicy(policy)
        if policy == .regular { application.activate() }
    }

    /// Titled document-style windows count; panels, menus and the status item do not.
    private static func isRegular(_ window: NSWindow) -> Bool {
        guard !(window is NSPanel), window.styleMask.contains(.titled), window.canBecomeMain else { return false }
        return window.isVisible || window.isMiniaturized
    }
}
