import Foundation
import MacselectPorts

/// Turns DiskArbitration callbacks (disk appeared, description changed, disappeared) into mount and unmount
/// events. Remembers the mount point per disk, so an unmount can be reported after the description lost it.
struct VolumeEventTracker: Sendable {
    private struct Mounted: Sendable {
        var mountPoint: URL
        var uuid: String?
    }

    private var mounted: [String: Mounted] = [:]

    init() {}

    /// A disk appeared, or its description changed (both carry the current description).
    mutating func update(_ description: DiskDescription) -> VolumeEvent? {
        let previous = mounted[description.identifier]
        if let info = description.volumeInfo {
            if let previous,
                DestinationPath.normalizedPath(previous.mountPoint)
                    == DestinationPath.normalizedPath(info.mountPoint)
            {
                return nil
            }
            mounted[description.identifier] = Mounted(mountPoint: info.mountPoint, uuid: info.uuid)
            return .mounted(info)
        }
        guard let previous else { return nil }
        mounted.removeValue(forKey: description.identifier)
        return .unmounted(mountPoint: previous.mountPoint, uuid: previous.uuid)
    }

    /// A disk disappeared.
    mutating func remove(_ description: DiskDescription) -> VolumeEvent? {
        guard let previous = mounted.removeValue(forKey: description.identifier) else { return nil }
        return .unmounted(mountPoint: previous.mountPoint, uuid: previous.uuid)
    }
}
