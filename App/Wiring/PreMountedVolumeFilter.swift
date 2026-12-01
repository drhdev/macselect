import Foundation
import MacselectPorts

/// Drops the `.mounted` events that `DiskArbitrationVolumeObserver` sends for volumes already mounted when a
/// stream starts (E26), so the trigger coordinator starts volume-triggered runs only for real mounts — not at
/// every app launch or whenever it resumes observation after the collections changed.
nonisolated struct PreMountedVolumeFilter: VolumeObserving {
    private let base: any VolumeObserving
    private let volumes: any VolumeInfoProviding

    /// - Parameters:
    ///   - base: the observer whose stream starts with the current volumes.
    ///   - volumes: lists the volumes mounted at the start of a stream.
    init(base: any VolumeObserving, volumes: any VolumeInfoProviding) {
        self.base = base
        self.volumes = volumes
    }

    func volumeEvents() -> AsyncStream<VolumeEvent> {
        // Requested synchronously so the underlying observation starts right away.
        let events = base.volumeEvents()
        let volumes = volumes
        let (stream, continuation) = AsyncStream.makeStream(of: VolumeEvent.self)
        let task = Task(priority: .utility) {
            var filter = Filter(alreadyMounted: await volumes.mountedVolumes())
            for await event in events where filter.passes(event) {
                continuation.yield(event)
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Removes each volume of the start snapshot from the stream once: its first `.mounted` is the
    /// initial report, an `.unmounted` means a later mount is real.
    struct Filter {
        private var pending: [Key]

        init(alreadyMounted: [VolumeInfo]) {
            pending = alreadyMounted.map(Key.init)
        }

        mutating func passes(_ event: VolumeEvent) -> Bool {
            switch event {
            case .mounted(let volume):
                let key = Key(volume)
                guard let index = pending.firstIndex(where: { $0.matches(key) }) else { return true }
                pending.remove(at: index)
                return false
            case .unmounted(let mountPoint, let uuid):
                let key = Key(uuid: uuid, mountPoint: mountPoint)
                pending.removeAll { $0.matches(key) }
                return true
            }
        }
    }

    /// Identifies a volume by UUID where known, otherwise by mount point.
    struct Key {
        let uuid: String?
        let path: String

        init(uuid: String?, mountPoint: URL) {
            self.uuid = uuid?.uppercased()
            self.path = mountPoint.standardizedFileURL.path(percentEncoded: false)
        }

        init(_ volume: VolumeInfo) {
            self.init(uuid: volume.uuid, mountPoint: volume.mountPoint)
        }

        func matches(_ other: Key) -> Bool {
            if let uuid, let otherUUID = other.uuid { return uuid == otherUUID }
            return trimmed(path) == trimmed(other.path)
        }

        private func trimmed(_ path: String) -> String {
            path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        }
    }
}
