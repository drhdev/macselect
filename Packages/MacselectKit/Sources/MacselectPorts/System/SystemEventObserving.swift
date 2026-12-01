/// System events relevant for schedules and catch-up runs.
public enum SystemEvent: Hashable, Sendable {
    case didWake
    case willSleep
    case sessionDidBecomeActive
    /// The clock or time zone changed; schedules must be recalculated.
    case clockChanged
}

/// Observes `NSWorkspace` notifications while the stream is consumed. Implemented by B3.
public protocol SystemEventObserving: Sendable {
    func events() -> AsyncStream<SystemEvent>
}
