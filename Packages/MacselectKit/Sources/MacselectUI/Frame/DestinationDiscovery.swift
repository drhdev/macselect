import Foundation
import MacselectPorts
import Observation

/// Connected drives and NAS devices offered in the destination picker. Observes only while `observe` runs,
/// i.e. while the popover is open (CLAUDE.md 3a: no background observation).
@Observable
final class DestinationDiscovery {
    /// Connected removable drives with a volume UUID, sorted by name.
    private(set) var drives: [VolumeInfo] = []
    /// Servers found via Bonjour, sorted by name.
    private(set) var servers: [DiscoveredServer] = []

    /// Loads the mounted drives, then follows volume events and network discovery until cancelled.
    func observe(
        volumes: any VolumeInfoProviding, volumeEvents: any VolumeObserving, network: any NetworkDiscovering,
        observesNetwork: Bool = true
    ) async {
        let events = volumeEvents.volumeEvents()
        let found = observesNetwork ? network.servers() : nil
        setDrives(await volumes.mountedVolumes())
        async let volumesDone: Void = follow(events)
        async let serversDone: Void = follow(found)
        _ = await (volumesDone, serversDone)
    }

    private func follow(_ events: AsyncStream<VolumeEvent>) async {
        for await event in events { apply(event) }
    }

    private func follow(_ found: AsyncStream<[DiscoveredServer]>?) async {
        guard let found else { return }
        for await list in found { setServers(list) }
    }

    /// Replaces the drive list with the removable drives among `volumes`.
    func setDrives(_ volumes: [VolumeInfo]) {
        drives = volumes.filter(Self.isOfferedDrive).sorted(by: Self.byName)
    }

    /// Applies a mount or unmount event.
    func apply(_ event: VolumeEvent) {
        switch event {
        case .mounted(let volume):
            guard Self.isOfferedDrive(volume) else { return }
            drives.removeAll { $0.uuid == volume.uuid || $0.mountPoint == volume.mountPoint }
            drives.append(volume)
            drives.sort(by: Self.byName)
        case .unmounted(let mountPoint, let uuid):
            drives.removeAll { $0.mountPoint == mountPoint || (uuid != nil && $0.uuid == uuid) }
        }
    }

    func setServers(_ list: [DiscoveredServer]) {
        servers = list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func isOfferedDrive(_ volume: VolumeInfo) -> Bool {
        volume.isRemovable && !volume.isNetwork && volume.uuid != nil
    }

    private static func byName(_ lhs: VolumeInfo, _ rhs: VolumeInfo) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
