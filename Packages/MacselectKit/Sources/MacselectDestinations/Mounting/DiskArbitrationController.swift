import DiskArbitration
import Foundation

/// Mounts volumes by UUID, unmounts and ejects via DiskArbitration (concept §4.6, §7.5).
///
/// DiskArbitration is a C API that delivers callbacks on a dispatch queue; this is the only place besides NetFS
/// where a `DispatchQueue` is used (CLAUDE.md §3). Every request creates its own short-lived `DASession` that
/// is unscheduled as soon as the request is answered, so nothing observes disks while idle.
struct DiskArbitrationController: RemovableDiskControlling {
    /// How long to wait for an attached disk to be reported before giving up.
    static let appearanceTimeout: DispatchTimeInterval = .seconds(3)

    private let queue = DispatchQueue(label: "local.macselect.destinations.diskarbitration", qos: .utility)

    init() {}

    func mountVolume(uuid: String) async -> MountResult? {
        let queue = queue
        return await withCheckedContinuation { continuation in
            let operation = DiskMountOperation(queue: queue) { continuation.resume(returning: $0) }
            queue.async { operation.start(volumeUUID: uuid) }
        }
    }

    func unmount(_ mountPoint: URL) async -> Bool {
        await perform(.unmount, at: mountPoint)
    }

    func eject(_ mountPoint: URL) async -> Bool {
        await perform(.eject, at: mountPoint)
    }

    private func perform(_ kind: DiskReleaseOperation.Kind, at mountPoint: URL) async -> Bool {
        let queue = queue
        return await withCheckedContinuation { continuation in
            let operation = DiskReleaseOperation(kind: kind, queue: queue) { continuation.resume(returning: $0) }
            queue.async { operation.start(mountPoint: mountPoint) }
        }
    }
}

// MARK: - Mount

/// One mount-by-UUID request. All state is touched only on the serial DiskArbitration queue, which is why the
/// class is `@unchecked Sendable`; it keeps itself alive through an unmanaged reference until it finishes.
private final class DiskMountOperation: @unchecked Sendable {
    private let queue: DispatchQueue
    private let completion: (MountResult?) -> Void
    private var session: DASession?
    private var isMounting = false
    private var isFinished = false
    private var context: UnsafeMutableRawPointer?

    init(queue: DispatchQueue, completion: @escaping (MountResult?) -> Void) {
        self.queue = queue
        self.completion = completion
    }

    func start(volumeUUID: String) {
        guard let cfUUID = CFUUIDCreateFromString(kCFAllocatorDefault, volumeUUID as CFString),
            let session = DASessionCreate(kCFAllocatorDefault)
        else { return finish(nil) }
        self.session = session
        let context = Unmanaged.passRetained(self).toOpaque()
        self.context = context
        DASessionSetDispatchQueue(session, queue)
        let match = [kDADiskDescriptionVolumeUUIDKey as String: cfUUID] as CFDictionary
        DARegisterDiskAppearedCallback(session, match, diskAppeared, context)
        queue.asyncAfter(deadline: .now() + DiskArbitrationController.appearanceTimeout) { [self] in
            if !isMounting { finish(nil) }
        }
    }

    fileprivate func appeared(_ disk: DADisk) {
        guard !isFinished, !isMounting else { return }
        if let mountPoint = DiskDescription(disk: disk).volumePath {
            return finish(MountResult(mountPoint: mountPoint, mountedByMacselect: false))
        }
        isMounting = true
        DADiskMount(disk, nil, DADiskMountOptions(kDADiskMountOptionDefault), diskMounted, context)
    }

    fileprivate func mounted(_ disk: DADisk, dissenter: DADissenter?) {
        if let dissenter {
            destinationLogger.error("Mounting a drive failed with status \(DADissenterGetStatus(dissenter))")
            return finish(nil)
        }
        let mountPoint = DiskDescription(disk: disk).volumePath
        finish(mountPoint.map { MountResult(mountPoint: $0, mountedByMacselect: true) })
    }

    private func finish(_ result: MountResult?) {
        guard !isFinished else { return }
        isFinished = true
        if let session {
            DAUnregisterCallback(session, unsafeBitCast(diskAppeared, to: UnsafeMutableRawPointer.self), context)
            DASessionSetDispatchQueue(session, nil)
        }
        session = nil
        completion(result)
        if let context {
            self.context = nil
            // Balances `passRetained` in `start`. A late mount callback cannot arrive: DiskArbitration calls it
            // exactly once and `finish` only runs after it when a mount was started.
            Unmanaged<DiskMountOperation>.fromOpaque(context).release()
        }
    }
}

private let diskAppeared: DADiskAppearedCallback = { disk, context in
    guard let context else { return }
    Unmanaged<DiskMountOperation>.fromOpaque(context).takeUnretainedValue().appeared(disk)
}

private let diskMounted: DADiskMountCallback = { disk, dissenter, context in
    guard let context else { return }
    Unmanaged<DiskMountOperation>.fromOpaque(context).takeUnretainedValue().mounted(disk, dissenter: dissenter)
}

// MARK: - Unmount and eject

/// One unmount or eject request; same threading rules as `DiskMountOperation`.
private final class DiskReleaseOperation: @unchecked Sendable {
    enum Kind {
        case unmount
        case eject
    }

    private let kind: Kind
    private let queue: DispatchQueue
    private let completion: (Bool) -> Void
    private var session: DASession?
    private var context: UnsafeMutableRawPointer?

    init(kind: Kind, queue: DispatchQueue, completion: @escaping (Bool) -> Void) {
        self.kind = kind
        self.queue = queue
        self.completion = completion
    }

    func start(mountPoint: URL) {
        guard let session = DASessionCreate(kCFAllocatorDefault),
            let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, mountPoint as CFURL)
        else { return completion(false) }
        self.session = session
        DASessionSetDispatchQueue(session, queue)
        let context = Unmanaged.passRetained(self).toOpaque()
        self.context = context
        switch kind {
        case .unmount:
            DADiskUnmount(disk, DADiskUnmountOptions(kDADiskUnmountOptionDefault), diskUnmounted, context)
        case .eject:
            let whole = DADiskCopyWholeDisk(disk) ?? disk
            DADiskUnmount(whole, DADiskUnmountOptions(kDADiskUnmountOptionWhole), diskUnmounted, context)
        }
    }

    fileprivate func unmounted(_ disk: DADisk, dissenter: DADissenter?) {
        if let dissenter {
            destinationLogger.error("Unmounting failed with status \(DADissenterGetStatus(dissenter))")
            return finish(false)
        }
        guard kind == .eject else { return finish(true) }
        DADiskEject(disk, DADiskEjectOptions(kDADiskEjectOptionDefault), diskEjected, context)
    }

    fileprivate func ejected(dissenter: DADissenter?) {
        if let dissenter {
            destinationLogger.error("Ejecting failed with status \(DADissenterGetStatus(dissenter))")
        }
        finish(dissenter == nil)
    }

    private func finish(_ success: Bool) {
        if let session { DASessionSetDispatchQueue(session, nil) }
        session = nil
        completion(success)
        if let context {
            self.context = nil
            Unmanaged<DiskReleaseOperation>.fromOpaque(context).release()
        }
    }
}

private let diskUnmounted: DADiskUnmountCallback = { disk, dissenter, context in
    guard let context else { return }
    Unmanaged<DiskReleaseOperation>.fromOpaque(context).takeUnretainedValue().unmounted(disk, dissenter: dissenter)
}

private let diskEjected: DADiskEjectCallback = { _, dissenter, context in
    guard let context else { return }
    Unmanaged<DiskReleaseOperation>.fromOpaque(context).takeUnretainedValue().ejected(dissenter: dissenter)
}
