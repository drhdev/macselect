import AppKit
import Foundation
import MacselectPorts
import MacselectTestSupport
import Synchronization
import Testing

@testable import MacselectTriggers

/// Stage 1: private notification centers, nothing reaches the system.
@Suite("WorkspaceEventObserver")
struct WorkspaceEventObserverTests {
    @Test func mapsWorkspaceAndClockNotifications() async {
        let workspace = NotificationCenter()
        let system = NotificationCenter()
        let observer = WorkspaceEventObserver(workspaceCenter: workspace, systemCenter: system)
        let stream = observer.events()

        workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
        workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
        workspace.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        system.post(name: .NSSystemClockDidChange, object: nil)
        system.post(name: .NSSystemTimeZoneDidChange, object: nil)

        var received: [SystemEvent] = []
        for await event in stream {
            received.append(event)
            if received.count == 5 { break }
        }
        #expect(received == [.didWake, .willSleep, .sessionDidBecomeActive, .clockChanged, .clockChanged])
    }

    @Test func ignoresUnrelatedNotifications() async {
        let workspace = NotificationCenter()
        let system = NotificationCenter()
        let stream = WorkspaceEventObserver(workspaceCenter: workspace, systemCenter: system).events()

        workspace.post(name: NSWorkspace.didMountNotification, object: nil)
        system.post(name: NSWorkspace.didWakeNotification, object: nil)
        workspace.post(name: NSWorkspace.didWakeNotification, object: nil)

        var iterator = stream.makeAsyncIterator()
        #expect(await iterator.next() == .didWake)
    }

    @Test func removedObserversReceiveNothing() {
        let center = NotificationCenter()
        let received = Counter()
        let registration = ObserverRegistration()
        registration.observe(NSWorkspace.didWakeNotification, on: center) { received.increment() }
        #expect(registration.count == 1)
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        registration.removeAll()
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        #expect(registration.count == 0)
        #expect(received.value == 1)
    }

    @Test func eventTablesCoverEverySystemEvent() {
        let mapped = Set((WorkspaceEventObserver.workspaceEvents + WorkspaceEventObserver.systemEvents).map(\.event))
        #expect(mapped == [.didWake, .willSleep, .sessionDidBecomeActive, .clockChanged])
    }

    /// Stage 2: the real shared workspace center; receives only, registers nothing.
    @Test(.tags(.system), .enabled(if: SystemTests.isEnabled))
    @MainActor
    func realWorkspaceObserverCreatesStream() async {
        let observer = WorkspaceEventObserver()
        let consumer = Task {
            for await _ in observer.events() {}
        }
        consumer.cancel()
        await consumer.value
    }
}

/// A thread-safe counter for notification handlers.
private final class Counter: Sendable {
    private let count = Atomic<Int>(0)

    func increment() { count.add(1, ordering: .relaxed) }

    var value: Int { count.load(ordering: .relaxed) }
}
