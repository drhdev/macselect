import Foundation
import MacselectModel

/// A volume that was made available for a run.
struct MountResult: Hashable, Sendable {
    var mountPoint: URL
    /// `true` when macselect mounted it and must unmount it again; `false` when it was already mounted.
    var mountedByMacselect: Bool
}

/// Mounts, unmounts and ejects disks via DiskArbitration. Internal seam so the resolver's state logic can be
/// tested without touching real drives.
protocol RemovableDiskControlling: Sendable {
    /// Mounts the volume with this UUID if its disk is attached; `nil` when no such disk is attached or the
    /// mount failed.
    func mountVolume(uuid: String) async -> MountResult?
    /// Unmounts one volume (also network volumes). Returns `false` when it stayed mounted.
    func unmount(_ mountPoint: URL) async -> Bool
    /// Unmounts all volumes of the whole disk and ejects it. Returns `false` when that failed.
    func eject(_ mountPoint: URL) async -> Bool
}

/// Mounts and unmounts SMB/NFS shares via NetFS.
protocol NetworkShareMounting: Sendable {
    func mount(_ url: URL, login: ShareLogin, displayName: String) async throws(MacselectError) -> MountResult
    func unmount(_ mountPoint: URL) async -> Bool
}

/// Reads the mount table, read-only.
protocol MountTableReading: Sendable {
    func networkMounts() -> [MountEntry]
}

/// Checks whether a host answers on a TCP port.
protocol HostProbing: Sendable {
    func isReachable(host: String, port: Int) async -> Bool
}
