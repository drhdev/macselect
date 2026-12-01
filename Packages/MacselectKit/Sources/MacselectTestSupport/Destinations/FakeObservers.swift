import MacselectPorts

/// Network discovery controlled by the test.
public final class FakeNetworkDiscovery: NetworkDiscovering, Sendable {
    public let source = EventSource<[DiscoveredServer]>()

    public init() {}

    public func servers() -> AsyncStream<[DiscoveredServer]> { source.stream() }
}

/// Reachability controlled by the test; one source for all hosts.
public final class FakeReachability: ReachabilityObserving, Sendable {
    public let source = EventSource<Bool>()

    public init() {}

    public func reachability(of host: String) -> AsyncStream<Bool> { source.stream() }
}

/// Volume events controlled by the test.
public final class FakeVolumeObserver: VolumeObserving, Sendable {
    public let source = EventSource<VolumeEvent>()

    public init() {}

    public func volumeEvents() -> AsyncStream<VolumeEvent> { source.stream() }
}

/// System events controlled by the test.
public final class FakeSystemEvents: SystemEventObserving, Sendable {
    public let source = EventSource<SystemEvent>()

    public init() {}

    public func events() -> AsyncStream<SystemEvent> { source.stream() }
}
