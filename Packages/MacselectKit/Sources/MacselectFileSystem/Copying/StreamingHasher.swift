import CryptoKit
import Darwin
import Foundation
import MacselectModel

/// Computes SHA-256 by streaming a file through one fixed buffer (CLAUDE.md 3a).
enum StreamingHasher {
    /// 1 MiB: large enough for few system calls, small enough to keep memory flat.
    static let bufferSize = 1 << 20

    /// Hashes a regular file.
    /// - Parameters:
    ///   - path: the file to read.
    ///   - bypassesCache: reads with `F_NOCACHE`, e.g. to check what really reached the disk.
    ///   - onChunk: receives the bytes hashed so far after every chunk.
    /// - Returns: the number of bytes and the lowercase hex digest.
    /// - Throws: `cancelled` when the task is cancelled between chunks, otherwise read errors.
    static func hash(
        path: String, bypassesCache: Bool = false, onChunk: (Int64) -> Void = { _ in }
    ) throws(MacselectError) -> (bytes: Int64, sha256: String) {
        let descriptor = open(path, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { throw FileSystemFailure.error(errno: errno, path: path, operation: .read) }
        defer { close(descriptor) }
        if bypassesCache { _ = fcntl(descriptor, F_NOCACHE, 1) }

        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bufferSize, alignment: 16)
        defer { buffer.deallocate() }
        var hasher = SHA256()
        var total: Int64 = 0
        while true {
            if Task.isCancelled { throw .cancelled }
            let count = read(descriptor, buffer.baseAddress, bufferSize)
            if count < 0 {
                if errno == EINTR { continue }
                throw FileSystemFailure.error(errno: errno, path: path, operation: .read)
            }
            if count == 0 { break }
            hasher.update(bufferPointer: UnsafeRawBufferPointer(rebasing: buffer[0..<count]))
            total += Int64(count)
            onChunk(total)
        }
        return (total, hex(hasher.finalize()))
    }

    /// Hashes data that is already in memory, e.g. the target of a symbolic link.
    static func hash(_ data: Data) -> String {
        hex(SHA256.hash(data: data))
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        let digits = Array("0123456789abcdef".utf8)
        var characters: [UInt8] = []
        characters.reserveCapacity(SHA256.byteCount * 2)
        for byte in digest {
            characters.append(digits[Int(byte >> 4)])
            characters.append(digits[Int(byte & 0x0F)])
        }
        return String(decoding: characters, as: UTF8.self)
    }
}
