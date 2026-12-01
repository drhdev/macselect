import Darwin
import Foundation
import IOKit

/// The open mount point folder and its facts. The descriptor is closed when the value goes away.
public struct OpenMount: ~Copyable {
    public let descriptor: Int32
    public let facts: MountFacts

    init(descriptor: Int32, facts: MountFacts) {
        self.descriptor = descriptor
        self.facts = facts
    }

    deinit {
        close(descriptor)
    }
}

/// Opens the mount point the app named and gathers `MountFacts` about it from the open descriptor.
public enum MountInspector {
    /// Opens the folder without following a final symbolic link and reads its facts.
    /// - Parameter mountPoint: absolute path from the request.
    /// - Returns: the open folder and its facts; the descriptor stays valid for the copy.
    /// - Throws: `notAMacselectImage` when the folder cannot be opened or inspected.
    public static func open(_ mountPoint: String) throws(HelperFailure) -> OpenMount {
        let descriptor = Darwin.open(mountPoint, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw HelperFailure(.notAMacselectImage, path: mountPoint, detail: "cannot open (errno \(errno))")
        }
        var volume = statfs()
        guard fstatfs(descriptor, &volume) == 0, let openedPath = path(of: descriptor) else {
            let code = errno
            close(descriptor)
            throw HelperFailure(.notAMacselectImage, path: mountPoint, detail: "cannot inspect (errno \(code))")
        }
        let mountedOn = string(from: volume.f_mntonname)
        let mountedFrom = string(from: volume.f_mntfromname)
        let parent = (mountedOn as NSString).deletingLastPathComponent
        let facts = MountFacts(
            openedPath: openedPath,
            mountedOnName: mountedOn,
            mountedFromName: mountedFrom,
            fileSystemType: string(from: volume.f_fstypename),
            ownerUID: volume.f_owner,
            flags: volume.f_flags,
            imagePath: imagePath(forDevice: mountedFrom),
            mountRoot: FileOwnership.of(path: parent)
        )
        return OpenMount(descriptor: descriptor, facts: facts)
    }

    /// Path of an open descriptor (`F_GETPATH`).
    public static func path(of descriptor: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(descriptor, F_GETPATH, &buffer) == 0 else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Looks up the backing file of a disk image device in the IORegistry (`image-path` of the
    /// `IOHDIXHDDrive` above the device's media).
    /// - Parameter device: e.g. `/dev/disk7s1`.
    /// - Returns: the image path; `nil` for devices that are not disk images.
    public static func imagePath(forDevice device: String) -> String? {
        guard device.hasPrefix("/dev/disk") else { return nil }
        let bsdName = String(device.dropFirst("/dev/".count))
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else { return nil }
        let media = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard media != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(media) }
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        guard
            let value = IORegistryEntrySearchCFProperty(
                media, kIOServicePlane, "image-path" as CFString, kCFAllocatorDefault, options)
        else { return nil }
        if let text = value as? String { return text }
        if let data = value as? Data {
            let bytes = data.prefix { $0 != 0 }
            return String(bytes: bytes, encoding: .utf8)
        }
        return nil
    }

    private static func string<T>(from tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }
}
