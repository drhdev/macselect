import Foundation
import Synchronization

/// Notification observers that are removed together, e.g. when a stream's consumer stops.
final class ObserverRegistration: Sendable {
    private struct Entry {
        let center: NotificationCenter
        let token: any NSObjectProtocol
    }

    private let entries = Mutex<[Entry]>([])

    /// Calls `handler` for every notification `name` posted on `center` until `removeAll()`.
    func observe(_ name: Notification.Name, on center: NotificationCenter, handler: @escaping @Sendable () -> Void) {
        entries.withLock { entries in
            let token = center.addObserver(forName: name, object: nil, queue: nil) { _ in handler() }
            entries.append(Entry(center: center, token: token))
        }
    }

    /// Removes all observers registered so far.
    func removeAll() {
        entries.withLock { entries in
            for entry in entries { entry.center.removeObserver(entry.token) }
            entries.removeAll()
        }
    }

    /// Number of active observers.
    var count: Int { entries.withLock { $0.count } }
}
