import Foundation
import MacselectPorts
import Network

/// Reachability of a NAS host as an event stream (concept §4.6, §7.6).
///
/// Event driven: every network path change from `NWPathMonitor` (Wi-Fi joined, cable plugged, wake from sleep)
/// triggers one short connection probe to the host; there is no polling. Observation runs only while the
/// stream is consumed and stops as soon as the consumer stops iterating (CLAUDE.md 3a).
public struct PathReachabilityObserver: ReachabilityObserving {
    private let probe: any HostProbing

    /// Creates an observer with the real connection probe.
    public init() {
        self.init(probe: ConnectionProbe())
    }

    init(probe: any HostProbing) {
        self.probe = probe
    }

    /// `host` may be a host name, `host:port` or a share URL. Emits `true`/`false` on every change, starting
    /// with the current state. An unusable host yields a single `false`.
    public func reachability(of host: String) -> AsyncStream<Bool> {
        let probe = probe
        guard let target = ProbeTarget(host) else {
            return AsyncStream { continuation in
                continuation.yield(false)
                continuation.finish()
            }
        }
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task(priority: .utility) {
                var state = ReachabilityState()
                for await path in NWPathMonitor() {
                    if Task.isCancelled { break }
                    let satisfied = path.status == .satisfied
                    let probed: Bool? =
                        ReachabilityState.needsProbe(pathSatisfied: satisfied)
                        ? await probe.isReachable(host: target.host, port: target.port) : nil
                    if Task.isCancelled { break }
                    if let value = state.record(pathSatisfied: satisfied, probeSucceeded: probed) {
                        continuation.yield(value)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
