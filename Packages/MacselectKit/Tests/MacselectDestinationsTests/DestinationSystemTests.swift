import Foundation
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDestinations

/// Stage 2: real DiskArbitration, mount table and network. Disabled until Phase T (`MACSELECT_SYSTEM_TESTS=1`).
/// None of them mounts, unmounts or ejects anything.
@Suite("Destinations on the real system", .tags(.system), .enabled(if: SystemTests.isEnabled))
struct DestinationSystemTests {
    @Test func volumeObserverReportsMountedVolumesAndStops() async {
        let observer = DiskArbitrationVolumeObserver(volumes: FakeVolumeInfoProvider())
        var first: VolumeEvent?
        for await event in observer.volumeEvents() {
            first = event
            break
        }
        guard case .mounted = first else {
            Issue.record("Expected the startup volume to be reported")
            return
        }
    }

    @Test func mountTableIsReadable() {
        // Read-only; the list may be empty when no share is mounted.
        _ = SystemMountTable().networkMounts()
    }

    @Test func reachabilityOfAnUnusedLocalPortIsFalse() async {
        let stream = PathReachabilityObserver(probe: ConnectionProbe(timeout: .seconds(2)))
            .reachability(of: "127.0.0.1:9")
        var first: Bool?
        for await value in stream {
            first = value
            break
        }
        #expect(first == false)
    }
}
