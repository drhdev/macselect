import DiskArbitration
import Foundation
import MacselectModel
import MacselectPorts

/// Mount and unmount events from DiskArbitration callbacks as an `AsyncStream` (concept §4.6, §7.6).
///
/// The stream starts with a `.mounted` event for every volume that is already mounted, so consumers know the
/// current state; afterwards it reports changes. Volume sizes are filled from `VolumeInfoProviding`. The
/// DiskArbitration session exists only while the stream is consumed.
public struct DiskArbitrationVolumeObserver: VolumeObserving {
    private let volumes: any VolumeInfoProviding

    /// `volumes` fills free and total space of mounted volumes.
    public init(volumes: any VolumeInfoProviding) {
        self.volumes = volumes
    }

    public func volumeEvents() -> AsyncStream<VolumeEvent> {
        let volumes = volumes
        let (raw, rawContinuation) = AsyncStream<VolumeEvent>.makeStream()
        let relay = DiskEventRelay(continuation: rawContinuation)
        return AsyncStream { continuation in
            let task = Task(priority: .utility) {
                for await event in raw {
                    continuation.yield(await Self.enriched(event, volumes: volumes))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
                relay.stop()
            }
            relay.start()
        }
    }

    private static func enriched(_ event: VolumeEvent, volumes: any VolumeInfoProviding) async -> VolumeEvent {
        guard case .mounted(let info) = event,
            let measured = try? await volumes.volume(containing: info.mountPoint)
        else { return event }
        var result = info
        result.availableBytes = measured.availableBytes
        result.totalBytes = measured.totalBytes
        return .mounted(result)
    }
}

/// Receives the DiskArbitration callbacks. All mutable state is touched only on its serial queue, which is why
/// it is `@unchecked Sendable`; it is retained by an unmanaged reference while registered.
private final class DiskEventRelay: @unchecked Sendable {
    private let queue = DispatchQueue(label: "local.macselect.destinations.volume-events", qos: .utility)
    private let continuation: AsyncStream<VolumeEvent>.Continuation
    private var tracker = VolumeEventTracker()
    private var session: DASession?
    private var context: UnsafeMutableRawPointer?

    init(continuation: AsyncStream<VolumeEvent>.Continuation) {
        self.continuation = continuation
    }

    func start() {
        queue.async { [self] in
            guard session == nil, let session = DASessionCreate(kCFAllocatorDefault) else { return }
            self.session = session
            let context = Unmanaged.passRetained(self).toOpaque()
            self.context = context
            let watched = [kDADiskDescriptionVolumePathKey] as CFArray
            DARegisterDiskAppearedCallback(session, nil, volumeDiskAppeared, context)
            DARegisterDiskDescriptionChangedCallback(session, nil, watched, volumeDiskChanged, context)
            DARegisterDiskDisappearedCallback(session, nil, volumeDiskDisappeared, context)
            DASessionSetDispatchQueue(session, queue)
        }
    }

    func stop() {
        queue.async { [self] in
            guard let session, let context else { return }
            DAUnregisterCallback(session, unsafeBitCast(volumeDiskAppeared, to: UnsafeMutableRawPointer.self), context)
            DAUnregisterCallback(session, unsafeBitCast(volumeDiskChanged, to: UnsafeMutableRawPointer.self), context)
            DAUnregisterCallback(
                session, unsafeBitCast(volumeDiskDisappeared, to: UnsafeMutableRawPointer.self), context)
            DASessionSetDispatchQueue(session, nil)
            self.session = nil
            self.context = nil
            continuation.finish()
            Unmanaged<DiskEventRelay>.fromOpaque(context).release()
        }
    }

    fileprivate func changed(_ disk: DADisk) {
        if let event = tracker.update(DiskDescription(disk: disk)) { continuation.yield(event) }
    }

    fileprivate func disappeared(_ disk: DADisk) {
        if let event = tracker.remove(DiskDescription(disk: disk)) { continuation.yield(event) }
    }
}

private let volumeDiskAppeared: DADiskAppearedCallback = { disk, context in
    guard let context else { return }
    Unmanaged<DiskEventRelay>.fromOpaque(context).takeUnretainedValue().changed(disk)
}

private let volumeDiskChanged: DADiskDescriptionChangedCallback = { disk, _, context in
    guard let context else { return }
    Unmanaged<DiskEventRelay>.fromOpaque(context).takeUnretainedValue().changed(disk)
}

private let volumeDiskDisappeared: DADiskDisappearedCallback = { disk, context in
    guard let context else { return }
    Unmanaged<DiskEventRelay>.fromOpaque(context).takeUnretainedValue().disappeared(disk)
}
