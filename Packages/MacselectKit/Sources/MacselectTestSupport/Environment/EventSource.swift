import Synchronization

/// A controllable `AsyncStream` source for fakes: tests call `send(_:)`, consumers get the values.
public final class EventSource<Element: Sendable>: Sendable {
    private let continuations = Mutex<[Int: AsyncStream<Element>.Continuation]>([:])
    private let nextID = Atomic<Int>(0)

    public init() {}

    /// A new stream; it ends when the consumer stops.
    public func stream() -> AsyncStream<Element> {
        let id = nextID.add(1, ordering: .relaxed).newValue
        let (stream, continuation) = AsyncStream<Element>.makeStream()
        continuation.onTermination = { [weak self] _ in
            _ = self?.continuations.withLock { $0.removeValue(forKey: id) }
        }
        continuations.withLock { $0[id] = continuation }
        return stream
    }

    public func send(_ element: Element) {
        let current = continuations.withLock { Array($0.values) }
        for continuation in current { continuation.yield(element) }
    }

    /// Number of active consumers, to check that nothing observes in the background.
    public var subscriberCount: Int { continuations.withLock { $0.count } }

    public func finish() {
        let current = continuations.withLock { dictionary in
            defer { dictionary.removeAll() }
            return Array(dictionary.values)
        }
        for continuation in current { continuation.finish() }
    }
}
