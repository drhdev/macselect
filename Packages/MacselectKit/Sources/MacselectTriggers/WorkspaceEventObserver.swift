import AppKit
import Foundation
import MacselectPorts

/// Wake, sleep, session and clock events from `NSWorkspace` and the system as an `AsyncStream`.
///
/// Observers exist only while a stream is consumed: they are added in `events()` and removed when the
/// consumer stops (CLAUDE.md 3a). Notifications are only received, nothing is registered with the system.
public final class WorkspaceEventObserver: SystemEventObserving {
    /// Notification names on the workspace center and the events they map to.
    static let workspaceEvents: [(name: Notification.Name, event: SystemEvent)] = [
        (NSWorkspace.didWakeNotification, .didWake),
        (NSWorkspace.willSleepNotification, .willSleep),
        (NSWorkspace.sessionDidBecomeActiveNotification, .sessionDidBecomeActive),
    ]

    /// Notification names on the default center and the events they map to.
    static let systemEvents: [(name: Notification.Name, event: SystemEvent)] = [
        (.NSSystemClockDidChange, .clockChanged),
        (.NSSystemTimeZoneDidChange, .clockChanged),
    ]

    private let workspaceCenter: NotificationCenter
    private let systemCenter: NotificationCenter

    /// Observes the shared workspace's notification center and the default center.
    @MainActor
    public convenience init() {
        self.init(workspaceCenter: NSWorkspace.shared.notificationCenter, systemCenter: .default)
    }

    /// Observes the given centers; tests pass their own centers.
    public init(workspaceCenter: NotificationCenter, systemCenter: NotificationCenter) {
        self.workspaceCenter = workspaceCenter
        self.systemCenter = systemCenter
    }

    /// A new stream of system events; its observers are removed when the consumer stops.
    public func events() -> AsyncStream<SystemEvent> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: SystemEvent.self, bufferingPolicy: .bufferingNewest(16))
        let registration = ObserverRegistration()
        for (name, event) in Self.workspaceEvents {
            registration.observe(name, on: workspaceCenter) { continuation.yield(event) }
        }
        for (name, event) in Self.systemEvents {
            registration.observe(name, on: systemCenter) { continuation.yield(event) }
        }
        continuation.onTermination = { _ in registration.removeAll() }
        return stream
    }
}
