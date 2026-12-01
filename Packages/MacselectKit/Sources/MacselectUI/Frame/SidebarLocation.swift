import Foundation
import MacselectModel
import MacselectPorts

/// A place in the "Locations" part of the sidebar (concept §6.2): favorites and connected volumes.
/// Clicking one opens it in the source pane.
struct SidebarLocation: Identifiable, Hashable, Sendable {
    enum Title: Hashable, Sendable {
        /// A fixed name from the String Catalog, e.g. "Home".
        case localized(String)
        /// A name that is not translated, e.g. a folder or volume name.
        case verbatim(String)
    }

    var id: URL { url }
    var url: URL
    var title: Title
    var symbolName: String

    /// Favorites for typical backup sources: home, Documents, Library, dotfiles and Volumes.
    static func favorites(home: URL) -> [SidebarLocation] {
        [
            SidebarLocation(url: home, title: .localized("Home"), symbolName: "house"),
            SidebarLocation(
                url: home.appending(path: "Documents", directoryHint: .isDirectory), title: .localized("Documents"),
                symbolName: "doc"),
            SidebarLocation(
                url: home.appending(path: "Library", directoryHint: .isDirectory), title: .localized("Library"),
                symbolName: "building.columns"),
            SidebarLocation(
                url: home.appending(path: ".ssh", directoryHint: .isDirectory), title: .verbatim("~/.ssh"),
                symbolName: "key"),
            SidebarLocation(
                url: home.appending(path: ".config", directoryHint: .isDirectory), title: .verbatim("~/.config"),
                symbolName: "gearshape"),
            SidebarLocation(
                url: URL(filePath: "/Volumes", directoryHint: .isDirectory), title: .localized("Volumes"),
                symbolName: "externaldrive.connected.to.line.below"),
        ]
    }

    /// Connected external drives and mounted network shares; the startup volume is left out.
    static func volumes(_ volumes: [VolumeInfo]) -> [SidebarLocation] {
        volumes
            .filter { !$0.isInternal || $0.isNetwork || $0.isRemovable }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { volume in
                SidebarLocation(
                    url: volume.mountPoint, title: .verbatim(volume.name),
                    symbolName: volume.isNetwork ? "server.rack" : "externaldrive")
            }
    }

    /// Applies a volume event to a list of mounted volumes.
    static func applying(_ event: VolumeEvent, to volumes: [VolumeInfo]) -> [VolumeInfo] {
        switch event {
        case .mounted(let volume):
            return volumes.filter { $0.mountPoint != volume.mountPoint } + [volume]
        case .unmounted(let mountPoint, _):
            return volumes.filter { $0.mountPoint != mountPoint }
        }
    }
}

extension EditorModel {
    /// Opens a sidebar location in the source pane, with the current folder on the back stack.
    func showInSource(_ url: URL) {
        guard url != sourceLocation else { return }
        sourceBackStack.append(sourceLocation)
        sourceForwardStack.removeAll()
        sourceLocation = url
        sourceSelection.removeAll()
    }
}
