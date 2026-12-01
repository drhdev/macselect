import Synchronization

/// Runs the release work of a session at most once, however often `release()` is called.
final class SessionRelease: Sendable {
    private let action: Mutex<(@Sendable () async -> Void)?>

    init(_ action: @escaping @Sendable () async -> Void) {
        self.action = Mutex(action)
    }

    /// A release that does nothing, for local folders.
    static let none = SessionRelease {}

    func run() async {
        guard let pending = action.withLock({ $0.take() }) else { return }
        await pending()
    }
}
