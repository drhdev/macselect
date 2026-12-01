import Foundation
import MacselectModel
import MacselectPorts

/// Destinations backed by folders of the in-memory file system. Tracks prepared and released sessions,
/// so tests can prove every session is released.
public actor FakeDestinationResolver: DestinationResolving {
    private let fileSystem: InMemoryFileSystem
    private var folders: [DestinationID: URL] = [:]
    private var availabilities: [DestinationID: DestinationAvailability] = [:]
    private var freeSpace: [DestinationID: Int64] = [:]
    public private(set) var preparedCount = 0
    public private(set) var releasedCount = 0

    public init(fileSystem: InMemoryFileSystem) {
        self.fileSystem = fileSystem
    }

    /// Maps a destination to a folder; defaults to `/Destinations/<id>`.
    public func configure(
        _ id: DestinationID, folder: URL? = nil, availability: DestinationAvailability? = nil,
        availableBytes: Int64 = 100_000_000_000
    ) {
        folders[id] = folder
        availabilities[id] = availability
        freeSpace[id] = availableBytes
    }

    public func availability(of destination: Destination) -> DestinationAvailability {
        availabilities[destination.id] ?? .available(volume(for: destination))
    }

    public func prepare(_ destination: Destination) async throws(MacselectError) -> any DestinationSession {
        switch availability(of: destination) {
        case .notConnected: throw .volumeNotFound(name: displayName(of: destination))
        case .unreachable: throw .destinationUnreachable(name: displayName(of: destination))
        case .available(let volume):
            let folder = folders[destination.id] ?? URL(filePath: "/Destinations/\(destination.id)")
            try await fileSystem.createDirectory(at: folder, ownerOnly: false)
            preparedCount += 1
            return FakeDestinationSession(
                destination: destination, folder: folder, volume: volume, resolver: self, fileSystem: fileSystem,
                availableBytes: freeSpace[destination.id] ?? volume.availableBytes)
        }
    }

    public func displayName(of destination: Destination) -> String {
        switch destination.kind {
        case .localFolder(let ref): ref.displayName
        case .removableVolume(let uuid, _, _): "Laufwerk \(uuid.prefix(4))"
        case .networkShare(let url, _): (url.host() ?? "") + url.path()
        }
    }

    func markReleased() {
        releasedCount += 1
    }

    private func volume(for destination: Destination) -> VolumeInfo {
        var volume = FakeVolumeInfoProvider.startupVolume
        volume.availableBytes = freeSpace[destination.id] ?? volume.availableBytes
        return volume
    }
}

/// Session returned by `FakeDestinationResolver`.
public struct FakeDestinationSession: DestinationSession {
    public let destination: Destination
    public let folder: URL
    public let volume: VolumeInfo
    let resolver: FakeDestinationResolver
    let fileSystem: InMemoryFileSystem
    let bytes: Int64

    init(
        destination: Destination, folder: URL, volume: VolumeInfo, resolver: FakeDestinationResolver,
        fileSystem: InMemoryFileSystem, availableBytes: Int64
    ) {
        self.destination = destination
        self.folder = folder
        self.volume = volume
        self.resolver = resolver
        self.fileSystem = fileSystem
        self.bytes = availableBytes
    }

    /// Extended attribute that marks files created by macselect.
    public static let markerAttribute = "local.macselect.image"

    public func availableBytes() async throws(MacselectError) -> Int64 { bytes }

    public func existingFiles() async throws(MacselectError) -> [DestinationFile] {
        var files: [DestinationFile] = []
        for item in try await fileSystem.contentsOfDirectory(at: folder, includeHidden: false) {
            let marker = try await fileSystem.extendedAttribute(Self.markerAttribute, at: item.url)
            files.append(
                DestinationFile(
                    url: item.url, name: item.name, size: item.size, creationDate: item.creationDate,
                    isMacselectImage: marker != nil))
        }
        return files
    }

    public func release() async {
        await resolver.markReleased()
    }
}
