import Foundation
import MacselectModel

/// Whether a destination can be used right now.
public enum DestinationAvailability: Hashable, Sendable {
    case available(VolumeInfo)
    /// Removable drive not connected.
    case notConnected
    /// Network share not reachable.
    case unreachable
}

/// A file at a destination, as seen by retention planning.
public struct DestinationFile: Hashable, Sendable {
    public var url: URL
    public var name: String
    public var size: Int64
    public var creationDate: Date?
    /// Created by macselect: name matches the template and the marker attribute is set.
    public var isMacselectImage: Bool

    public init(url: URL, name: String, size: Int64, creationDate: Date?, isMacselectImage: Bool) {
        self.url = url
        self.name = name
        self.size = size
        self.creationDate = creationDate
        self.isMacselectImage = isMacselectImage
    }
}

/// A prepared destination for the duration of a run. Writing `.partial` files, renaming and retention
/// go through `FileCopying`/`FileWriting` below `folder`.
public protocol DestinationSession: Sendable {
    var destination: Destination { get }
    /// Folder that receives the images, created if needed.
    var folder: URL { get }
    var volume: VolumeInfo { get }

    func availableBytes() async throws(MacselectError) -> Int64
    /// Files in `folder`, with the macselect marker evaluated.
    func existingFiles() async throws(MacselectError) -> [DestinationFile]
    /// Unmounts shares macselect mounted itself and ejects removable drives if configured.
    /// Always called, also after errors and cancellation.
    func release() async
}

/// Makes destinations available: local folders, removable drives (DiskArbitration) and SMB/NFS shares
/// (NetFS). Implemented by B2.
public protocol DestinationResolving: Sendable {
    func availability(of destination: Destination) async -> DestinationAvailability
    /// Mounts a share if needed and creates the target folder.
    func prepare(_ destination: Destination) async throws(MacselectError) -> any DestinationSession
    /// Human-readable name, e.g. "nas.local/backup" or the volume name.
    func displayName(of destination: Destination) async -> String
}
