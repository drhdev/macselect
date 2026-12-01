import Darwin
import Foundation

/// Reads network mounts from the kernel's mount table with `getfsstat(2)`. Read-only, no wakeups.
struct SystemMountTable: MountTableReading {
    init() {}

    func networkMounts() -> [MountEntry] {
        let count = getfsstat(nil, 0, MNT_NOWAIT)
        guard count > 0 else { return [] }
        let buffer = UnsafeMutableBufferPointer<statfs>.allocate(capacity: Int(count))
        defer { buffer.deallocate() }
        let filled = getfsstat(buffer.baseAddress, Int32(buffer.count * MemoryLayout<statfs>.stride), MNT_NOWAIT)
        guard filled > 0 else { return [] }
        return buffer.prefix(min(Int(filled), buffer.count)).compactMap { entry in
            let type = Self.string(from: entry.f_fstypename)
            guard type == "smbfs" || type == "nfs" else { return nil }
            return MountEntry(
                mountPoint: URL(filePath: Self.string(from: entry.f_mntonname), directoryHint: .isDirectory),
                source: Self.string(from: entry.f_mntfromname),
                fileSystemType: type)
        }
    }

    private static func string<Tuple>(from tuple: Tuple) -> String {
        withUnsafeBytes(of: tuple) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}
