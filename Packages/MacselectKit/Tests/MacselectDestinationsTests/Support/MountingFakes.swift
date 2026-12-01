import Foundation
import MacselectModel
import MacselectPorts
import Synchronization

@testable import MacselectDestinations

/// Records DiskArbitration requests instead of touching drives.
final class FakeDiskController: RemovableDiskControlling {
    private let state = Mutex(State())

    struct State {
        var attached: [String: URL] = [:]
        var mounted: [String] = []
        var unmounted: [URL] = []
        var ejected: [URL] = []
    }

    /// Makes `mountVolume(uuid:)` succeed with `mountPoint`.
    func attach(uuid: String, at mountPoint: URL) {
        state.withLock { $0.attached[uuid] = mountPoint }
    }

    var snapshot: State { state.withLock { $0 } }

    func mountVolume(uuid: String) async -> MountResult? {
        state.withLock { state in
            guard let mountPoint = state.attached[uuid] else { return nil }
            state.mounted.append(uuid)
            return MountResult(mountPoint: mountPoint, mountedByMacselect: true)
        }
    }

    func unmount(_ mountPoint: URL) async -> Bool {
        state.withLock { $0.unmounted.append(mountPoint) }
        return true
    }

    func eject(_ mountPoint: URL) async -> Bool {
        state.withLock { $0.ejected.append(mountPoint) }
        return true
    }
}

/// Records NetFS requests; never mounts anything.
final class FakeShareMounter: NetworkShareMounting {
    struct Request: Equatable {
        var url: URL
        var login: String
    }

    private let state = Mutex<(requests: [Request], unmounted: [URL], result: Result<MountResult, MacselectError>)>(
        ([], [], .failure(.networkMountFailed(url: "", detail: "not configured"))))

    func succeed(at mountPoint: URL) {
        state.withLock { $0.result = .success(MountResult(mountPoint: mountPoint, mountedByMacselect: true)) }
    }

    func fail(with error: MacselectError) {
        state.withLock { $0.result = .failure(error) }
    }

    var requests: [Request] { state.withLock { $0.requests } }
    var unmounted: [URL] { state.withLock { $0.unmounted } }

    func mount(_ url: URL, login: ShareLogin, displayName: String) async throws(MacselectError) -> MountResult {
        let result = state.withLock { state in
            state.requests.append(Request(url: url, login: login.description))
            return state.result
        }
        return try result.get()
    }

    func unmount(_ mountPoint: URL) async -> Bool {
        state.withLock { $0.unmounted.append(mountPoint) }
        return true
    }
}

/// A mount table set by the test.
final class FakeMountTable: MountTableReading {
    private let entries = Mutex<[MountEntry]>([])

    func set(_ newEntries: [MountEntry]) {
        entries.withLock { $0 = newEntries }
    }

    func networkMounts() -> [MountEntry] {
        entries.withLock { $0 }
    }
}

/// Answers reachability probes from a fixed value and counts them.
final class FakeProbe: HostProbing {
    private let state = Mutex<(reachable: Bool, probes: [String])>((false, []))

    func setReachable(_ value: Bool) {
        state.withLock { $0.reachable = value }
    }

    var probes: [String] { state.withLock { $0.probes } }

    func isReachable(host: String, port: Int) async -> Bool {
        state.withLock { state in
            state.probes.append("\(host):\(port)")
            return state.reachable
        }
    }
}
