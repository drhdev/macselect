import Foundation
import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectDestinations

@Suite("Observer state logic")
struct ObservingStateTests {
    // MARK: Probe targets

    @Test(arguments: [
        ("nas.local", "nas.local", 445), ("NAS.local.", "nas.local", 445), ("nas.local:2049", "nas.local", 2049),
        ("[fe80::1]:139", "fe80::1", 139), ("[fe80::1]", "fe80::1", 445), ("fe80::1", "fe80::1", 445),
        ("smb://nas.local/backup", "nas.local", 445), ("nfs://nas.local/volume1", "nas.local", 2049),
        ("smb://nas.local:4450/backup", "nas.local", 4450),
    ])
    func probeTargets(_ text: String, _ host: String, _ port: Int) throws {
        let target = try #require(ProbeTarget(text))
        #expect(target.host == host)
        #expect(target.port == port)
    }

    @Test(arguments: ["", "  ", ":445", "nas.local:0", "nas.local:70000", "nas.local:abc", "[fe80::1", "smb:///x"])
    func invalidProbeTargets(_ text: String) {
        #expect(ProbeTarget(text) == nil)
    }

    // MARK: Reachability state

    @Test func firstResultIsAlwaysReported() {
        var state = ReachabilityState()
        #expect(state.record(pathSatisfied: false, probeSucceeded: nil) == false)
    }

    @Test func onlyChangesAreReported() {
        var state = ReachabilityState()
        #expect(state.record(pathSatisfied: true, probeSucceeded: true) == true)
        #expect(state.record(pathSatisfied: true, probeSucceeded: true) == nil)
        #expect(state.record(pathSatisfied: true, probeSucceeded: false) == false)
        #expect(state.record(pathSatisfied: false, probeSucceeded: nil) == nil)
        #expect(state.record(pathSatisfied: true, probeSucceeded: true) == true)
    }

    @Test func noProbeWithoutNetwork() {
        #expect(!ReachabilityState.needsProbe(pathSatisfied: false))
        #expect(ReachabilityState.needsProbe(pathSatisfied: true))
    }

    @Test func invalidHostYieldsSingleFalse() async {
        var values: [Bool] = []
        for await value in PathReachabilityObserver(probe: FakeProbe()).reachability(of: "") {
            values.append(value)
        }
        #expect(values == [false])
    }

    // MARK: Discovery

    @Test func serviceNamesBecomeLocalHosts() {
        #expect(DiscoveredServerList.localHostName(forServiceName: "DiskStation") == "diskstation.local")
        #expect(DiscoveredServerList.localHostName(forServiceName: "My NAS (2)") == "my-nas-2.local")
        #expect(DiscoveredServerList.localHostName(forServiceName: "  ") == nil)
        #expect(DiscoveredServerList.localHostName(forServiceName: "Ünïcode") == "n-code.local")
    }

    @Test func serversAreDeduplicatedAndSorted() {
        let servers = DiscoveredServerList.servers(fromServiceNames: ["nas 10", "Backup", "nas 2", "NAS 2", "", "?"])
        #expect(servers.map(\.name) == ["Backup", "nas 2", "nas 10"])
        #expect(servers.map(\.host) == ["backup.local", "nas-2.local", "nas-10.local"])
        #expect(servers.allSatisfy { $0.offersSMB })
    }

    // MARK: Volume events

    private func disk(_ id: String, path: String?, uuid: String? = "UUID-1", kind: String = "exfat") -> DiskDescription
    {
        DiskDescription(
            identifier: id, volumePath: path.map { URL(filePath: $0, directoryHint: .isDirectory) },
            volumeName: "USB", volumeUUID: uuid, volumeKind: kind, isRemovable: true)
    }

    @Test func mountAndUnmountAreReportedOnce() throws {
        var tracker = VolumeEventTracker()
        let mounted = tracker.update(disk("disk4s1", path: "/Volumes/USB"))
        guard case .mounted(let info) = mounted else {
            Issue.record("Expected a mount event")
            return
        }
        #expect(info.uuid == "UUID-1")
        #expect(info.fileSystem == .exfat)
        #expect(tracker.update(disk("disk4s1", path: "/Volumes/USB")) == nil)
        #expect(
            tracker.update(disk("disk4s1", path: nil))
                == .unmounted(mountPoint: URL(filePath: "/Volumes/USB", directoryHint: .isDirectory), uuid: "UUID-1"))
        #expect(tracker.update(disk("disk4s1", path: nil)) == nil)
    }

    @Test func disappearingMountedDiskReportsUnmount() {
        var tracker = VolumeEventTracker()
        _ = tracker.update(disk("disk4s1", path: "/Volumes/USB"))
        #expect(
            tracker.remove(disk("disk4s1", path: nil))
                == .unmounted(mountPoint: URL(filePath: "/Volumes/USB", directoryHint: .isDirectory), uuid: "UUID-1"))
        #expect(tracker.remove(disk("disk4s1", path: nil)) == nil)
    }

    @Test func unmountedDiskAppearingIsSilent() {
        var tracker = VolumeEventTracker()
        #expect(tracker.update(disk("disk5", path: nil)) == nil)
        #expect(tracker.remove(disk("disk5", path: nil)) == nil)
    }

    @Test func networkVolumesCarryNoUUID() throws {
        let info = try #require(disk("nas", path: "/Volumes/backup", uuid: "X", kind: "smbfs").volumeInfo)
        #expect(info.isNetwork)
        #expect(info.uuid == nil)
        #expect(info.fileSystem == .smb)
        #expect(!info.isInternal)
    }

    @Test(arguments: [
        ("apfs", FileSystemKind.apfs), ("hfs", .hfsPlus), ("exfat", .exfat), ("msdos", .fat32), ("smbfs", .smb),
        ("nfs", .nfs), ("ntfs", .other("ntfs")),
    ])
    func fileSystemKinds(_ kind: String, _ expected: FileSystemKind) {
        #expect(DiskDescription.fileSystemKind(kind) == expected)
    }

    // MARK: NetFS status

    @Test func netFSStatusMapping() {
        #expect(NetFSStatus.error(for: 80, displayName: "nas/backup") == .passwordIncorrect)
        #expect(NetFSStatus.error(for: 81, displayName: "nas/backup") == .passwordMissing)
        #expect(NetFSStatus.error(for: -128, displayName: "nas/backup") == .cancelled)
        #expect(NetFSStatus.error(for: 65, displayName: "nas/backup") == .destinationUnreachable(name: "nas/backup"))
        guard case .networkMountFailed(let url, let detail) = NetFSStatus.error(for: 2, displayName: "nas/backup")
        else {
            Issue.record("Expected networkMountFailed")
            return
        }
        #expect(url == "nas/backup")
        #expect(detail.contains("(2)"))
    }
}
