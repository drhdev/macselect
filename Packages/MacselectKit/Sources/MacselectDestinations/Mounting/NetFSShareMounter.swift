import Darwin
import Foundation
import MacselectModel
import NetFS
import Synchronization

/// Mounts SMB and NFS shares as the logged-in user with NetFS (concept §7.5, §12.4).
///
/// Shares are mounted without Finder UI (`NoUI`) and hidden from the Finder sidebar (`MNT_DONTBROWSE`), like
/// the temporary images. Unmounting goes through DiskArbitration so other apps can object. NetFS reports on a
/// dispatch queue; that queue is one of the two allowed bridges (CLAUDE.md §3).
struct NetFSShareMounter: NetworkShareMounting {
    private let queue = DispatchQueue(label: "local.macselect.destinations.netfs", qos: .utility)
    private let disks: any RemovableDiskControlling

    init(disks: any RemovableDiskControlling) {
        self.disks = disks
    }

    func mount(_ url: URL, login: ShareLogin, displayName: String) async throws(MacselectError) -> MountResult {
        let outcome = await requestMount(url, login: login)
        if outcome.status == 0 || outcome.status == EEXIST, let path = outcome.mountPoints.first {
            return MountResult(
                mountPoint: URL(filePath: path, directoryHint: .isDirectory),
                mountedByMacselect: outcome.status == 0)
        }
        destinationLogger.error("Mounting a share failed with status \(outcome.status)")
        throw NetFSStatus.error(for: outcome.status, displayName: displayName)
    }

    func unmount(_ mountPoint: URL) async -> Bool {
        await disks.unmount(mountPoint)
    }

    // MARK: - NetFS bridge

    private struct Outcome: Sendable {
        var status: Int32
        var mountPoints: [String]
    }

    private func requestMount(_ url: URL, login: ShareLogin) async -> Outcome {
        let queue = queue
        return await withCheckedContinuation { (continuation: CheckedContinuation<Outcome, Never>) in
            let once = Mutex(Optional(continuation))
            let resume: @Sendable (Outcome) -> Void = { outcome in
                once.withLock { $0.take() }?.resume(returning: outcome)
            }
            let openOptions = NSMutableDictionary()
            openOptions["UIOption"] = "NoUI"
            let mountOptions = NSMutableDictionary()
            mountOptions["MountFlags"] = NSNumber(value: MNT_DONTBROWSE)
            var user: CFString?
            var password: CFString?
            switch login {
            case .none:
                break
            case .guest:
                openOptions["Guest"] = true
            case .user(let name, let secret):
                user = name as CFString
                // NetFS only accepts the password as a string; it lives just for this call and is never logged.
                password = secret.withUnsafeBytes { String(decoding: $0, as: UTF8.self) } as CFString
            }
            var requestID: AsyncRequestID?
            let status = NetFSMountURLAsync(
                url as CFURL, nil, user, password, openOptions as CFMutableDictionary,
                mountOptions as CFMutableDictionary, &requestID, queue
            ) { status, _, mountPoints in
                resume(Outcome(status: status, mountPoints: (mountPoints as? [String]) ?? []))
            }
            if status != 0 {
                resume(Outcome(status: status, mountPoints: []))
            }
        }
    }
}

/// Translates NetFS status codes (POSIX errors plus NetFS codes) into `MacselectError`.
enum NetFSStatus {
    /// NetFS: the user cancelled or authentication was refused.
    static let userCancelled: Int32 = -128
    static let authenticationFailed: Int32 = 80  // EAUTH
    static let needsAuthentication: Int32 = 81  // ENEEDAUTH

    static func error(for status: Int32, displayName: String) -> MacselectError {
        switch status {
        case authenticationFailed, EACCES, EPERM:
            .passwordIncorrect
        case needsAuthentication:
            .passwordMissing
        case ECANCELED, userCancelled:
            .cancelled
        case EHOSTUNREACH, EHOSTDOWN, ENETUNREACH, ETIMEDOUT, ECONNREFUSED:
            .destinationUnreachable(name: displayName)
        default:
            .networkMountFailed(url: displayName, detail: describe(status))
        }
    }

    static func describe(_ status: Int32) -> String {
        status > 0 ? "\(String(cString: strerror(status))) (\(status))" : "NetFS status \(status)"
    }
}
