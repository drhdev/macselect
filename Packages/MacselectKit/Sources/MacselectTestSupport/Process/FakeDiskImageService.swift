import Foundation
import MacselectModel
import MacselectPorts

/// Simulates encrypted images: remembers each image's password, mounts into the in-memory file system
/// and tracks attached images, so tests can prove that a run leaves nothing attached.
public actor FakeDiskImageService: DiskImageServicing {
    public enum Operation: String, Hashable, Sendable {
        case create, attach, detach, convert, verify, changePassword, compact
    }

    private let fileSystem: InMemoryFileSystem
    private var passwords: [URL: SecretData] = [:]
    private var attached: [URL: MountedImage] = [:]
    private var mountCounter = 0
    private var failures: [Operation: MacselectError] = [:]
    public private(set) var log: [Operation] = []

    public init(fileSystem: InMemoryFileSystem) {
        self.fileSystem = fileSystem
    }

    /// The next call of `operation` throws `error`.
    public func fail(_ operation: Operation, with error: MacselectError) {
        failures[operation] = error
    }

    public var attachedCount: Int { attached.count }

    public func create(_ request: CreateImageRequest, password: SecretData) async throws(MacselectError) -> URL {
        try record(.create)
        try await fileSystem.write(Data("image".utf8), to: request.url, ownerOnly: true)
        passwords[request.url] = password
        return request.url
    }

    public func attach(_ image: URL, password: SecretData) async throws(MacselectError) -> MountedImage {
        try record(.attach)
        guard let stored = passwords[image] else { throw .diskImageFailed(operation: "attach", detail: "no image") }
        guard stored.matches(password) else { throw .passwordIncorrect }
        mountCounter += 1
        let mounted = MountedImage(
            imageURL: image, mountPoint: URL(filePath: "/Volumes/fake-\(mountCounter)", directoryHint: .isDirectory),
            devicePath: "/dev/disk\(100 + mountCounter)")
        try await fileSystem.createDirectory(at: mounted.mountPoint, ownerOnly: false)
        attached[image] = mounted
        return mounted
    }

    public func detach(_ mounted: MountedImage, force: Bool) async throws(MacselectError) {
        try record(.detach)
        attached.removeValue(forKey: mounted.imageURL)
        try await fileSystem.removeItem(at: mounted.mountPoint)
    }

    public func convert(_ request: ConvertImageRequest, password: SecretData) async throws(MacselectError) -> URL {
        try record(.convert)
        guard passwords[request.source]?.matches(password) == true else { throw .passwordIncorrect }
        try await fileSystem.write(Data("final".utf8), to: request.destination, ownerOnly: true)
        passwords[request.destination] = password
        return request.destination
    }

    public func verify(_ image: URL) async throws(MacselectError) {
        try record(.verify)
    }

    public func verify(_ image: URL, password: SecretData) async throws(MacselectError) {
        try record(.verify)
        guard passwords[image]?.matches(password) == true else { throw .passwordIncorrect }
    }

    public func changePassword(of image: URL, from old: SecretData, to new: SecretData) async throws(MacselectError) {
        try record(.changePassword)
        guard passwords[image]?.matches(old) == true else { throw .passwordIncorrect }
        passwords[image] = new
    }

    public func compact(_ image: URL, password: SecretData) async throws(MacselectError) {
        try record(.compact)
    }

    public func attachedImages() async throws(MacselectError) -> [MountedImage] {
        Array(attached.values)
    }

    private func record(_ operation: Operation) throws(MacselectError) {
        if Task.isCancelled { throw .cancelled }
        log.append(operation)
        if let error = failures.removeValue(forKey: operation) { throw error }
    }
}
