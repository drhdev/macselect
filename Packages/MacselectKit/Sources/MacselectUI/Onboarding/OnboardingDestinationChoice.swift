import Foundation
import MacselectModel
import MacselectPorts

/// The destination tile picked in the "Where?" step.
enum OnboardingDestinationChoice: Hashable, Sendable {
    /// A connected drive.
    case volume(VolumeInfo)
    /// A folder chosen with "Choose Folder…".
    case folder(URL)
    /// A NAS found on the network; the share name is entered separately.
    case server(DiscoveredServer)

    /// Subfolder created on drives, so macselect never writes into the root of someone's drive.
    static let driveSubfolder = "macselect"

    /// Builds the destination of the first collection.
    /// - Parameters:
    ///   - shareName: the share on a NAS, e.g. `backup`; required for `server`.
    ///   - username: the NAS user; empty for guest access or NFS.
    ///   - home: the user's home folder, to store folders with `~`.
    /// - Returns: the destination, or `nil` when the choice is incomplete.
    func destination(shareName: String, username: String, home: URL) -> Destination? {
        switch self {
        case .volume(let volume):
            if volume.isRemovable, let uuid = volume.uuid {
                return Destination(
                    kind: .removableVolume(volumeUUID: uuid, subfolder: Self.driveSubfolder, ejectAfterRun: false))
            }
            let folder = volume.mountPoint.appending(path: Self.driveSubfolder, directoryHint: .isDirectory)
            return Destination(kind: .localFolder(SourceRef(url: folder, home: home)))
        case .folder(let url):
            return Destination(kind: .localFolder(SourceRef(url: url, home: home)))
        case .server(let server):
            let share = shareName.trimmingCharacters(in: .whitespacesAndNewlines.union(["/"]))
            guard !share.isEmpty else { return nil }
            var components = URLComponents()
            components.scheme = Destination.NetworkProtocol.smb.rawValue
            components.host = server.host
            components.path = "/" + share
            guard let url = components.url else { return nil }
            let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
            return Destination(kind: .networkShare(url: url, username: user.isEmpty ? nil : user))
        }
    }

    var requiresShareName: Bool {
        if case .server = self { return true }
        return false
    }
}
