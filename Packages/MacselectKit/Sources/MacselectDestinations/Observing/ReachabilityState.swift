/// Turns raw reachability checks into events: the first result is always reported, afterwards only changes.
struct ReachabilityState: Equatable, Sendable {
    private(set) var lastReported: Bool?

    init() {}

    /// Records a check and returns the value to report, or `nil` when nothing changed.
    mutating func record(pathSatisfied: Bool, probeSucceeded: Bool?) -> Bool? {
        let reachable = pathSatisfied && (probeSucceeded ?? false)
        guard reachable != lastReported else { return nil }
        lastReported = reachable
        return reachable
    }

    /// Whether a probe is needed for this path: without a usable network the host is unreachable anyway.
    static func needsProbe(pathSatisfied: Bool) -> Bool {
        pathSatisfied
    }
}
