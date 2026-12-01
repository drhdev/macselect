import Foundation
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("DestinationDiscovery")
struct DestinationDiscoveryTests {
    private func drive(_ name: String, uuid: String?, removable: Bool = true, network: Bool = false) -> VolumeInfo {
        VolumeInfo(
            name: name, uuid: uuid, mountPoint: URL(filePath: "/Volumes/\(name)"), fileSystem: .apfs,
            availableBytes: 1, totalBytes: 2, isInternal: false, isRemovable: removable, isNetwork: network)
    }

    @Test func offersOnlyRemovableDrivesWithUUIDSortedByName() {
        let discovery = DestinationDiscovery()
        discovery.setDrives([
            drive("Zeta", uuid: "Z"), drive("alpha", uuid: "A"), drive("NoUUID", uuid: nil),
            drive("Share", uuid: "S", network: true), drive("Fixed", uuid: "F", removable: false),
        ])
        #expect(discovery.drives.map(\.name) == ["alpha", "Zeta"])
    }

    @Test func mountAndUnmountEventsUpdateTheList() {
        let discovery = DestinationDiscovery()
        discovery.apply(.mounted(drive("KEY", uuid: "K")))
        discovery.apply(.mounted(drive("KEY", uuid: "K")))
        #expect(discovery.drives.map(\.name) == ["KEY"])
        discovery.apply(.unmounted(mountPoint: URL(filePath: "/Volumes/KEY"), uuid: nil))
        #expect(discovery.drives.isEmpty)
    }

    @Test func observesOnlyWhileRunning() async {
        let discovery = DestinationDiscovery()
        let volumes = FakeVolumeInfoProvider(volumes: [drive("KEY", uuid: "K")])
        let events = FakeVolumeObserver()
        let network = FakeNetworkDiscovery()
        let task = Task { await discovery.observe(volumes: volumes, volumeEvents: events, network: network) }
        #expect(await eventually { events.source.subscriberCount == 1 && network.source.subscriberCount == 1 })
        #expect(await eventually { discovery.drives.count == 1 })

        network.source.send([DiscoveredServer(name: "NAS", host: "nas.local", offersSMB: true)])
        events.source.send(.mounted(drive("Backup", uuid: "B")))
        #expect(await eventually { discovery.servers.map(\.host) == ["nas.local"] && discovery.drives.count == 2 })

        task.cancel()
        await task.value
        #expect(await eventually { events.source.subscriberCount == 0 && network.source.subscriberCount == 0 })
    }

    @Test func skipsNetworkWhenNotWanted() async {
        let discovery = DestinationDiscovery()
        let events = FakeVolumeObserver()
        let network = FakeNetworkDiscovery()
        let task = Task {
            await discovery.observe(
                volumes: FakeVolumeInfoProvider(volumes: []), volumeEvents: events, network: network,
                observesNetwork: false)
        }
        #expect(await eventually { events.source.subscriberCount == 1 })
        #expect(network.source.subscriberCount == 0)
        task.cancel()
        await task.value
    }
}
