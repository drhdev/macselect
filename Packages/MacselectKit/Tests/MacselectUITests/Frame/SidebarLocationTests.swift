import Foundation
import MacselectPorts
import Testing

@testable import MacselectUI

@MainActor
@Suite("SidebarLocation")
struct SidebarLocationTests {
    private let home = URL(filePath: "/Users/preview", directoryHint: .isDirectory)

    private func volume(_ name: String, isInternal: Bool = false, network: Bool = false) -> VolumeInfo {
        VolumeInfo(
            name: name, uuid: name, mountPoint: URL(filePath: "/Volumes/\(name)"), fileSystem: .apfs,
            availableBytes: 1, totalBytes: 2, isInternal: isInternal, isRemovable: !isInternal && !network,
            isNetwork: network)
    }

    @Test func favoritesStartAtHome() {
        let favorites = SidebarLocation.favorites(home: home)
        #expect(favorites.first?.url == home)
        #expect(favorites.contains { $0.url.lastPathComponent == ".ssh" })
        #expect(Set(favorites.map(\.id)).count == favorites.count)
    }

    @Test func volumesLeaveOutTheStartupVolume() {
        let locations = SidebarLocation.volumes([
            volume("Macintosh HD", isInternal: true), volume("NAS", network: true),
        ])
        #expect(locations.map(\.title) == [.verbatim("NAS")])
        #expect(locations.first?.symbolName == "server.rack")
    }

    @Test func volumeEventsAreApplied() {
        var volumes = SidebarLocation.applying(.mounted(volume("KEY")), to: [])
        volumes = SidebarLocation.applying(.mounted(volume("KEY")), to: volumes)
        #expect(volumes.count == 1)
        volumes = SidebarLocation.applying(
            .unmounted(mountPoint: URL(filePath: "/Volumes/KEY"), uuid: nil), to: volumes)
        #expect(volumes.isEmpty)
    }

    @Test func showInSourcePushesTheBackStack() {
        let editor = EditorModel(sourceLocation: home)
        let documents = home.appending(path: "Documents", directoryHint: .isDirectory)
        editor.showInSource(documents)
        editor.showInSource(documents)
        #expect(editor.sourceLocation == documents)
        #expect(editor.sourceBackStack == [home])
        #expect(editor.sourceForwardStack.isEmpty)
    }
}
