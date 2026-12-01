import Foundation
import MacselectModel
import MacselectPorts

/// Makes destinations available for runs (concept §7.5): local folders, removable drives found by volume UUID
/// (DiskArbitration) and SMB/NFS shares (NetFS).
///
/// Shares and drives that were already mounted stay mounted. What macselect mounts itself is unmounted again
/// when the last session using it is released; drives with "eject after run" are ejected.
public struct SystemDestinationResolver: DestinationResolving {
    private let files: DestinationFileServices
    private let secrets: any SecretStoring
    private let bookmarks: (any BookmarkResolving)?
    private let homeDirectory: URL
    private let disks: any RemovableDiskControlling
    private let shares: any NetworkShareMounting
    private let mountTable: any MountTableReading
    private let probe: any HostProbing
    private let registry: MountRegistry

    /// Creates the resolver with the real DiskArbitration, NetFS and network probe. `homeDirectory` expands
    /// `~` in local folder paths (from `AppPaths`); `bookmarks` finds moved local folders again.
    public init(
        files: DestinationFileServices, secrets: any SecretStoring, bookmarks: (any BookmarkResolving)?,
        homeDirectory: URL
    ) {
        let disks = DiskArbitrationController()
        self.init(
            files: files, secrets: secrets, bookmarks: bookmarks, homeDirectory: homeDirectory, disks: disks,
            shares: NetFSShareMounter(disks: disks), mountTable: SystemMountTable(), probe: ConnectionProbe(),
            registry: MountRegistry())
    }

    init(
        files: DestinationFileServices, secrets: any SecretStoring, bookmarks: (any BookmarkResolving)?,
        homeDirectory: URL, disks: any RemovableDiskControlling, shares: any NetworkShareMounting,
        mountTable: any MountTableReading, probe: any HostProbing, registry: MountRegistry
    ) {
        self.files = files
        self.secrets = secrets
        self.bookmarks = bookmarks
        self.homeDirectory = homeDirectory
        self.disks = disks
        self.shares = shares
        self.mountTable = mountTable
        self.probe = probe
        self.registry = registry
    }

    // MARK: DestinationResolving

    /// Checks without mounting anything. A reachable share that is not mounted yet is reported as available
    /// with a placeholder volume (free space `0`) until `prepare` mounts it.
    public func availability(of destination: Destination) async -> DestinationAvailability {
        switch destination.kind {
        case .localFolder(let reference):
            let folder = await localFolderURL(reference)
            if let mountPoint = DestinationPath.volumeMountPoint(of: folder),
                !(await files.reader.itemExists(at: mountPoint))
            {
                return .notConnected
            }
            guard let volume = try? await files.volumes.volume(containing: await nearestExisting(folder)) else {
                return .notConnected
            }
            return .available(volume)
        case .removableVolume(let uuid, _, _):
            guard let volume = await mountedVolume(uuid: uuid) else { return .notConnected }
            return .available(volume)
        case .networkShare(let url, _):
            guard let address = try? ShareAddress(url: url) else { return .unreachable }
            if let mounted = mountedShare(address), let volume = try? await files.volumes.volume(containing: mounted.0)
            {
                return .available(volume)
            }
            guard await probe.isReachable(host: address.host, port: address.probePort) else { return .unreachable }
            return .available(Self.placeholderVolume(for: address))
        }
    }

    public func prepare(_ destination: Destination) async throws(MacselectError) -> any DestinationSession {
        try await prepareSession(destination)
    }

    /// Like `prepare`, but returns the concrete session with the transfer and retention helpers.
    public func prepareSession(_ destination: Destination) async throws(MacselectError) -> ManagedDestinationSession {
        switch destination.kind {
        case .localFolder(let reference):
            return try await prepareLocal(destination, reference: reference)
        case .removableVolume(let uuid, let subfolder, let eject):
            return try await prepareRemovable(destination, uuid: uuid, subfolder: subfolder, eject: eject)
        case .networkShare(let url, let username):
            return try await prepareShare(destination, url: url, username: username)
        }
    }

    public func displayName(of destination: Destination) async -> String {
        switch destination.kind {
        case .localFolder(let reference):
            return reference.displayName
        case .removableVolume(let uuid, _, _):
            return await mountedVolume(uuid: uuid)?.name ?? String(uuid.prefix(8))
        case .networkShare(let url, _):
            return (try? ShareAddress(url: url).displayName) ?? ShareAddress.redacted(url)
        }
    }

    // MARK: - Local folder

    private func prepareLocal(_ destination: Destination, reference: SourceRef) async throws(MacselectError)
        -> ManagedDestinationSession
    {
        let folder = await localFolderURL(reference)
        if let mountPoint = DestinationPath.volumeMountPoint(of: folder),
            !(await files.reader.itemExists(at: mountPoint))
        {
            throw .volumeNotFound(name: mountPoint.lastPathComponent)
        }
        try await files.writer.createDirectory(at: folder, ownerOnly: false)
        let volume = try await files.volumes.volume(containing: folder)
        return ManagedDestinationSession(
            destination: destination, folder: folder, volume: volume, files: files, release: .none)
    }

    private func localFolderURL(_ reference: SourceRef) async -> URL {
        if let bookmark = reference.bookmark, let bookmarks,
            let resolution = try? await bookmarks.resolveBookmark(bookmark)
        {
            return resolution.url
        }
        return reference.resolvedURL(home: homeDirectory)
    }

    /// The folder itself or its closest existing parent, to find the volume of a folder not created yet.
    private func nearestExisting(_ url: URL) async -> URL {
        var current = url.standardizedFileURL
        while current.pathComponents.count > 1, !(await files.reader.itemExists(at: current)) {
            current = current.deletingLastPathComponent()
        }
        return current
    }

    // MARK: - Removable drive

    private func prepareRemovable(_ destination: Destination, uuid: String, subfolder: String, eject: Bool)
        async throws(MacselectError) -> ManagedDestinationSession
    {
        let components = try DestinationPath.components(ofSubfolder: subfolder)
        let mount: MountResult
        if let volume = await mountedVolume(uuid: uuid) {
            mount = MountResult(mountPoint: volume.mountPoint, mountedByMacselect: false)
        } else if let mounted = await disks.mountVolume(uuid: uuid) {
            mount = mounted
        } else {
            throw .volumeNotFound(name: String(uuid.prefix(8)))
        }
        await registry.checkIn(mount.mountPoint, mountedByMacselect: mount.mountedByMacselect)
        let release = SessionRelease { [registry, disks] in
            guard case .lastUserDone(let mountedByMacselect) = await registry.checkOut(mount.mountPoint) else {
                return
            }
            if eject {
                if !(await disks.eject(mount.mountPoint)) {
                    destinationLogger.error("The drive could not be ejected after the run")
                }
            } else if mountedByMacselect, !(await disks.unmount(mount.mountPoint)) {
                destinationLogger.error("The drive macselect mounted could not be unmounted")
            }
        }
        return try await makeSession(
            destination, base: mount.mountPoint, components: components, release: release)
    }

    private func mountedVolume(uuid: String) async -> VolumeInfo? {
        await files.volumes.mountedVolumes().first {
            $0.uuid?.compare(uuid, options: [.caseInsensitive]) == .orderedSame
        }
    }

    // MARK: - Network share

    private func prepareShare(_ destination: Destination, url: URL, username: String?) async throws(MacselectError)
        -> ManagedDestinationSession
    {
        let address = try ShareAddress(url: url)
        let mount: MountResult
        let components: [String]
        if let (mountPoint, remainder) = mountedShare(address) {
            mount = MountResult(mountPoint: mountPoint, mountedByMacselect: false)
            components = remainder
        } else {
            let login = try await ShareLogin.resolve(for: address, url: url, username: username, secrets: secrets)
            mount = try await shares.mount(address.mountURL, login: login, displayName: address.displayName)
            components = address.subfolderComponents
        }
        await registry.checkIn(mount.mountPoint, mountedByMacselect: mount.mountedByMacselect)
        let release = SessionRelease { [registry, shares] in
            guard await registry.checkOut(mount.mountPoint) == .lastUserDone(mountedByMacselect: true) else {
                return
            }
            if !(await shares.unmount(mount.mountPoint)) {
                destinationLogger.error("The share macselect mounted could not be unmounted")
            }
        }
        return try await makeSession(destination, base: mount.mountPoint, components: components, release: release)
    }

    /// The mount point of `address` (or of a parent export) and the components below it, if mounted.
    private func mountedShare(_ address: ShareAddress) -> (URL, [String])? {
        for entry in mountTable.networkMounts() {
            guard let source = MountSource(entry: entry), let remainder = address.remainder(below: source) else {
                continue
            }
            return (entry.mountPoint, remainder)
        }
        return nil
    }

    static func placeholderVolume(for address: ShareAddress) -> VolumeInfo {
        VolumeInfo(
            name: address.shareComponents.last ?? address.host, uuid: nil,
            mountPoint: URL(filePath: "/Volumes/\(address.shareComponents.last ?? address.host)"),
            fileSystem: address.networkProtocol == .smb ? .smb : .nfs, availableBytes: 0, totalBytes: 0,
            isInternal: false, isRemovable: false, isNetwork: true)
    }

    // MARK: - Shared

    /// Creates the image folder below the mount point. When that fails, the volume is released again right
    /// away so nothing stays mounted.
    private func makeSession(
        _ destination: Destination, base: URL, components: [String], release: SessionRelease
    ) async throws(MacselectError) -> ManagedDestinationSession {
        let folder = DestinationPath.folder(base, appending: components)
        do {
            try await files.writer.createDirectory(at: folder, ownerOnly: false)
            let volume = try await files.volumes.volume(containing: folder)
            return ManagedDestinationSession(
                destination: destination, folder: folder, volume: volume, files: files, release: release)
        } catch {
            await release.run()
            throw error
        }
    }
}
