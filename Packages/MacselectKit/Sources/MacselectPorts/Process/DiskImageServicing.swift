import Foundation
import MacselectModel

/// Writable image formats used during a run.
public enum WritableImageFormat: String, Hashable, Sendable {
    /// `SPARSE`, a single file; temporary image of a run.
    case sparseImage
    /// `SPARSEBUNDLE`, many band files; continuous archive at the destination.
    case sparseBundle
}

/// Final formats of a new image per run.
public enum FinalImageFormat: String, Hashable, Sendable {
    /// `ULFO`, LZFSE-compressed and read-only.
    case compressed
    /// `UDRO`, read-only without compression, for already compressed content.
    case readOnly
}

public struct CreateImageRequest: Hashable, Sendable {
    public var url: URL
    public var volumeName: String
    public var sizeBytes: Int64
    public var format: WritableImageFormat
    public var lowPriority: Bool

    public init(url: URL, volumeName: String, sizeBytes: Int64, format: WritableImageFormat, lowPriority: Bool = false)
    {
        self.url = url
        self.volumeName = volumeName
        self.sizeBytes = sizeBytes
        self.format = format
        self.lowPriority = lowPriority
    }
}

public struct ConvertImageRequest: Hashable, Sendable {
    public var source: URL
    public var destination: URL
    public var format: FinalImageFormat
    public var lowPriority: Bool

    public init(source: URL, destination: URL, format: FinalImageFormat, lowPriority: Bool = false) {
        self.source = source
        self.destination = destination
        self.format = format
        self.lowPriority = lowPriority
    }
}

/// An image attached with `-nobrowse -mountrandom`.
public struct MountedImage: Hashable, Sendable {
    public var imageURL: URL
    public var mountPoint: URL
    /// e.g. `/dev/disk7`
    public var devicePath: String

    public init(imageURL: URL, mountPoint: URL, devicePath: String) {
        self.imageURL = imageURL
        self.mountPoint = mountPoint
        self.devicePath = devicePath
    }
}

/// Encrypted disk images through `/usr/bin/hdiutil` (AES-256, APFS, passwords only via stdin).
/// Implemented by A4.
public protocol DiskImageServicing: Sendable {
    func create(_ request: CreateImageRequest, password: SecretData) async throws(MacselectError) -> URL
    func attach(_ image: URL, password: SecretData) async throws(MacselectError) -> MountedImage
    func detach(_ mounted: MountedImage, force: Bool) async throws(MacselectError)
    func convert(_ request: ConvertImageRequest, password: SecretData) async throws(MacselectError) -> URL
    /// Verifies an unencrypted image. Prefer `verify(_:password:)` (E19).
    func verify(_ image: URL) async throws(MacselectError)
    /// Verifies an encrypted image; hdiutil needs the passphrase to read it (E19).
    func verify(_ image: URL, password: SecretData) async throws(MacselectError)
    func changePassword(of image: URL, from old: SecretData, to new: SecretData) async throws(MacselectError)
    /// Gives back unused space of a sparse image or bundle.
    func compact(_ image: URL, password: SecretData) async throws(MacselectError)
    /// All currently attached images, used to clean up orphans after a crash.
    func attachedImages() async throws(MacselectError) -> [MountedImage]
}

extension DiskImageServicing {
    /// Default for conformers written before E19: ignores the passphrase.
    public func verify(_ image: URL, password: SecretData) async throws(MacselectError) {
        try await verify(image)
    }
}
