import Foundation
import MacselectModel
import MacselectPorts

/// Pure value transformations of collections and destinations used by the window frame.
enum CollectionEditing {
    /// `base` if unused, otherwise `base 2`, `base 3`, … (case-insensitive comparison).
    static func uniqueName(_ base: String, existing: [String]) -> String {
        let taken = Set(existing.map { $0.lowercased() })
        guard taken.contains(base.lowercased()) else { return base }
        var counter = 2
        while taken.contains("\(base) \(counter)".lowercased()) { counter += 1 }
        return "\(base) \(counter)"
    }

    /// A fresh, empty collection with a unique name.
    static func newCollection(baseName: String, existing: [BackupCollection]) -> BackupCollection {
        BackupCollection(name: uniqueName(baseName, existing: existing.map(\.name)))
    }

    /// A copy with new identifiers for the collection and its destinations. A password of its own stays
    /// referenced, because the keychain item belongs to the original collection.
    static func duplicate(
        _ collection: BackupCollection, name baseName: String, existing: [BackupCollection]
    ) -> BackupCollection {
        var copy = collection
        copy.id = CollectionID()
        copy.name = uniqueName(baseName, existing: existing.map(\.name))
        copy.destinations = collection.destinations.map { destination in
            var newDestination = destination
            newDestination.id = DestinationID()
            return newDestination
        }
        return copy
    }

    // MARK: Destinations

    /// A destination for a connected removable drive; `nil` for drives without a volume UUID.
    static func destination(forDrive volume: VolumeInfo, subfolder: String = "macselect") -> Destination? {
        guard let uuid = volume.uuid else { return nil }
        return Destination(kind: .removableVolume(volumeUUID: uuid, subfolder: subfolder, ejectAfterRun: false))
    }

    /// Builds `smb://host/share` or `nfs://host/path` from the fields of the share form.
    /// Returns `nil` when host or path are empty or invalid.
    static func networkShareURL(protocol networkProtocol: Destination.NetworkProtocol, host: String, path: String)
        -> URL?
    {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "/")))
        guard !trimmedHost.isEmpty, !trimmedPath.isEmpty, !trimmedHost.contains("/"), !trimmedHost.contains(" ")
        else { return nil }
        var components = URLComponents()
        components.scheme = networkProtocol.rawValue
        components.host = trimmedHost
        components.path = "/" + trimmedPath
        return components.url
    }

    /// A network share destination; the user name is dropped for NFS, which has no login.
    static func networkDestination(url: URL, username: String) -> Destination {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let isNFS = url.scheme?.lowercased() == Destination.NetworkProtocol.nfs.rawValue
        return Destination(kind: .networkShare(url: url, username: isNFS || trimmed.isEmpty ? nil : trimmed))
    }

    /// Whether the collection already writes to this destination (same folder, drive or share).
    static func contains(_ destinations: [Destination], sameAs candidate: Destination) -> Bool {
        destinations.contains { existing in
            switch (existing.kind, candidate.kind) {
            case (.localFolder(let lhs), .localFolder(let rhs)): lhs.path == rhs.path
            case (.removableVolume(let lhs, let lhsFolder, _), .removableVolume(let rhs, let rhsFolder, _)):
                lhs == rhs && lhsFolder == rhsFolder
            case (.networkShare(let lhs, _), .networkShare(let rhs, _)): lhs == rhs
            default: false
            }
        }
    }

    /// Sets `ejectAfterRun` of a removable drive destination; other kinds are returned unchanged.
    static func settingEjectAfterRun(_ eject: Bool, of destination: Destination) -> Destination {
        guard case .removableVolume(let uuid, let subfolder, _) = destination.kind else { return destination }
        var changed = destination
        changed.kind = .removableVolume(volumeUUID: uuid, subfolder: subfolder, ejectAfterRun: eject)
        return changed
    }
}
