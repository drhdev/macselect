import Foundation
import MacselectModel
import MacselectPorts

/// Login item state in memory.
public actor FakeLoginItemManager: LoginItemManaging {
    private var current: LoginItemStatus

    public init(status: LoginItemStatus = .notRegistered) {
        current = status
    }

    public func status() -> LoginItemStatus { current }

    public func register() throws(MacselectError) {
        current = .enabled
    }

    public func unregister() throws(MacselectError) {
        current = .notRegistered
    }
}

/// Records notifications instead of showing them.
public actor RecordingNotifier: Notifying {
    public private(set) var posted: [UserNotice] = []
    private let authorized: Bool

    public init(authorized: Bool = true) {
        self.authorized = authorized
    }

    public func requestAuthorization() -> Bool { authorized }

    public func post(_ notice: UserNotice) {
        posted.append(notice)
    }
}

/// A helper that copies within the in-memory file system and honors an allowlist.
public actor FakePrivilegedFileReader: PrivilegedFileReading {
    private let fileSystem: InMemoryFileSystem
    private var status: HelperStatus
    private var allowlist: Set<String> = []

    public init(fileSystem: InMemoryFileSystem, status: HelperStatus = .installed(version: "1.0")) {
        self.fileSystem = fileSystem
        self.status = status
    }

    public func helperStatus() -> HelperStatus { status }

    public func registerHelper() throws(MacselectError) {
        status = .installed(version: "1.0")
    }

    public func unregisterHelper() throws(MacselectError) {
        status = .notInstalled
    }

    public func updateAllowlist(_ paths: [URL]) throws(MacselectError) {
        allowlist = Set(paths.map { $0.path(percentEncoded: false) })
    }

    public func copy(_ items: [PrivilegedCopyItem], into image: MountedImage) async throws(MacselectError)
        -> [CopyResult]
    {
        guard case .installed = status else { throw .helperNotInstalled }
        var results: [CopyResult] = []
        for item in items {
            let path = item.source.path(percentEncoded: false)
            guard allowlist.contains(path) else { throw .helperRejected(path: path) }
            let target = image.mountPoint.appending(path: item.targetPath)
            let data = try await fileSystem.readData(at: item.source)
            try await fileSystem.write(data, to: target, ownerOnly: false)
            results.append(CopyResult(bytes: Int64(data.count), sha256: InMemoryFileSystem.hash(data)))
        }
        return results
    }
}
