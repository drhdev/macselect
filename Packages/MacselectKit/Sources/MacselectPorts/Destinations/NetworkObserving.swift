import Foundation

/// A server found via Bonjour.
public struct DiscoveredServer: Hashable, Sendable, Identifiable {
    public var id: String { host }
    public var name: String
    public var host: String
    public var offersSMB: Bool

    public init(name: String, host: String, offersSMB: Bool) {
        self.name = name
        self.host = host
        self.offersSMB = offersSMB
    }
}

/// Finds NAS devices (`_smb._tcp`). Browses only while the stream is consumed. Implemented by B2.
public protocol NetworkDiscovering: Sendable {
    func servers() -> AsyncStream<[DiscoveredServer]>
}

/// Reachability of a host as an event stream (`NWPathMonitor` plus a connection probe), only while
/// consumed, so nothing is observed without a share trigger (CLAUDE.md 3a). Implemented by B2.
public protocol ReachabilityObserving: Sendable {
    func reachability(of host: String) -> AsyncStream<Bool>
}

/// A volume event from DiskArbitration.
public enum VolumeEvent: Hashable, Sendable {
    case mounted(VolumeInfo)
    case unmounted(mountPoint: URL, uuid: String?)
}

/// Mount and unmount events. Implemented by B2.
public protocol VolumeObserving: Sendable {
    func volumeEvents() -> AsyncStream<VolumeEvent>
}
