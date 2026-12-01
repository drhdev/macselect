import Foundation
import MacselectModel
import MacselectPorts
import Synchronization

/// Bookmarks are the UTF-8 path; `moves` simulates items moved after the bookmark was made.
public final class FakeBookmarkResolver: BookmarkResolving, Sendable {
    private let moves = Mutex<[String: String]>([:])

    public init() {}

    public func simulateMove(from oldPath: String, to newPath: String) {
        moves.withLock { $0[oldPath] = newPath }
    }

    public func makeBookmark(for url: URL) async throws(MacselectError) -> Data {
        Data(url.path(percentEncoded: false).utf8)
    }

    public func resolveBookmark(_ data: Data) async throws(MacselectError) -> BookmarkResolution {
        let path = String(decoding: data, as: UTF8.self)
        if let moved = moves.withLock({ $0[path] }) {
            return BookmarkResolution(url: URL(filePath: moved), isStale: true)
        }
        return BookmarkResolution(url: URL(filePath: path), isStale: false)
    }
}

/// Volumes defined by the test. `volume(containing:)` picks the longest matching mount point.
public final class FakeVolumeInfoProvider: VolumeInfoProviding, Sendable {
    private let volumes: Mutex<[VolumeInfo]>

    public init(volumes: [VolumeInfo] = [FakeVolumeInfoProvider.startupVolume]) {
        self.volumes = Mutex(volumes)
    }

    public static let startupVolume = VolumeInfo(
        name: "Macintosh HD", uuid: "00000000-0000-4000-8000-000000000000", mountPoint: URL(filePath: "/"),
        fileSystem: .apfs, availableBytes: 500_000_000_000, totalBytes: 1_000_000_000_000, isInternal: true,
        isRemovable: false, isNetwork: false)

    public func setVolumes(_ newVolumes: [VolumeInfo]) {
        volumes.withLock { $0 = newVolumes }
    }

    public func volume(containing url: URL) async throws(MacselectError) -> VolumeInfo {
        let path = url.path(percentEncoded: false)
        let match = volumes.withLock { list in
            list.filter { path.hasPrefix($0.mountPoint.path(percentEncoded: false)) }
                .max { $0.mountPoint.path().count < $1.mountPoint.path().count }
        }
        guard let match else { throw .volumeNotFound(name: path) }
        return match
    }

    public func mountedVolumes() async -> [VolumeInfo] {
        volumes.withLock { $0 }
    }
}

public final class FakePermissionChecker: PermissionChecking, Sendable {
    private let granted: Mutex<Bool>

    public init(fullDiskAccess: Bool = true) {
        granted = Mutex(fullDiskAccess)
    }

    public func setFullDiskAccess(_ value: Bool) {
        granted.withLock { $0 = value }
    }

    public func hasFullDiskAccess() async -> Bool {
        granted.withLock { $0 }
    }
}
