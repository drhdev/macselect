import Foundation
import MacselectModel
import MacselectPorts
import os

/// `PrivilegedFileReading` through the root helper (concept §12.5). Lives in the app and the CLI.
///
/// - Status: `SMAppService` reports pending approval; otherwise the helper counts as installed if it
///   answers `version()` (which also covers an installation by `scripts/helper-install.sh`).
/// - Allowlist: written with `/usr/libexec/authopen`, which asks for an administrator password itself and
///   creates the file as root. The content goes through stdin, never through arguments. The helper is
///   contacted first, because it creates the root-owned folder for the allowlist when it starts.
/// - Copy: requests are checked locally with the same rules as in the helper, sent in chunks of at most
///   `HelperCopyRequest.maximumItemCount` files, and the reply must cover every file in order.
public struct XPCPrivilegedFileReader: PrivilegedFileReading {
    private static let logger = Logger(subsystem: "local.macselect", category: "HelperClient")
    /// Writes a file with administrator authorization, without a shell.
    static let authopen = URL(filePath: "/usr/libexec/authopen")

    private let configuration: HelperConfiguration
    private let registrar: any HelperServiceRegistering
    private let connector: any HelperConnecting
    private let processRunner: any ProcessRunning

    /// Creates the real client.
    /// - Parameters:
    ///   - configuration: `HelperConfiguration.forBundleIdentifier(Bundle.main.bundleIdentifier)`.
    ///   - processRunner: runs `authopen` (the composition root passes `SystemProcessRunner`).
    public init(configuration: HelperConfiguration, processRunner: any ProcessRunning) {
        self.init(
            configuration: configuration,
            registrar: SMAppServiceRegistrar(plistName: configuration.launchDaemonPlistName),
            connector: XPCHelperConnector(configuration: configuration),
            processRunner: processRunner)
    }

    /// Creates a client with explicit seams, for tests.
    public init(
        configuration: HelperConfiguration, registrar: any HelperServiceRegistering, connector: any HelperConnecting,
        processRunner: any ProcessRunning
    ) {
        self.configuration = configuration
        self.registrar = registrar
        self.connector = connector
        self.processRunner = processRunner
    }

    // MARK: - PrivilegedFileReading

    public func helperStatus() async -> HelperStatus {
        if registrar.status() == .requiresApproval { return .requiresApproval }
        do {
            let version = try await connector.version()
            return version == HelperConfiguration.protocolVersion
                ? .installed(version: version) : .outdated(version: version)
        } catch {
            return .notInstalled
        }
    }

    public func registerHelper() async throws(MacselectError) {
        try registrar.register()
    }

    public func unregisterHelper() async throws(MacselectError) {
        try await registrar.unregister()
    }

    public func updateAllowlist(_ paths: [URL]) async throws(MacselectError) {
        let data: Data
        do {
            data = try AllowlistFile.encode(paths.map { $0.standardizedFileURL.path(percentEncoded: false) })
        } catch {
            throw Self.map(error)
        }
        do {
            _ = try await connector.version()
        } catch {
            throw .helperNotInstalled
        }
        let request = ProcessRequest(
            executable: Self.authopen, arguments: Self.authopenArguments(allowlistPath: configuration.allowlistPath),
            standardInput: SecretData(bytes: [UInt8](data)))
        let result = try await processRunner.run(request)
        guard result.exitCode == 0 else {
            let detail = String(decoding: result.standardError, as: UTF8.self)
            Self.logger.error("authopen failed with \(result.exitCode)")
            throw .processFailed(executable: "authopen", exitCode: result.exitCode, detail: detail)
        }
    }

    public func copy(_ items: [PrivilegedCopyItem], into image: MountedImage) async throws(MacselectError)
        -> [CopyResult]
    {
        guard !items.isEmpty else { return [] }
        let mountPoint = image.mountPoint.standardizedFileURL.path(percentEncoded: false)
        var results: [CopyResult] = []
        results.reserveCapacity(items.count)
        var start = items.startIndex
        while start < items.endIndex {
            let end = min(start + HelperCopyRequest.maximumItemCount, items.endIndex)
            results += try await copyChunk(items[start..<end], mountPoint: mountPoint)
            start = end
        }
        return results
    }

    // MARK: - Helpers

    /// `authopen -c -m 0644 -w <path>`: create if missing, truncate, write stdin.
    static func authopenArguments(allowlistPath: String) -> [String] {
        ["-c", "-m", "0644", "-w", allowlistPath]
    }

    private func copyChunk(_ items: ArraySlice<PrivilegedCopyItem>, mountPoint: String) async throws(MacselectError)
        -> [CopyResult]
    {
        let sources = items.map { $0.source.standardizedFileURL.path(percentEncoded: false) }
        let targets = items.map(\.targetPath)
        let request: HelperCopyRequest
        do {
            request = try HelperCopyRequest(sourcePaths: sources, targetPaths: targets, mountPoint: mountPoint)
        } catch {
            throw Self.map(error)
        }
        let reply: Data
        do {
            reply = try await connector.copyAllowlisted(
                sourcePaths: sources, targetPaths: request.items.map(\.targetPath), mountPoint: mountPoint)
        } catch {
            throw Self.map(error)
        }
        return try Self.decode(reply, expecting: request.items.map(\.targetPath))
    }

    /// Decodes the reply and checks that it covers every requested file in order.
    static func decode(_ reply: Data, expecting targets: [String]) throws(MacselectError) -> [CopyResult] {
        let decoded: [HelperCopyResult]
        do {
            decoded = try JSONDecoder().decode([HelperCopyResult].self, from: reply)
        } catch {
            throw .writeFailed(path: targets.first ?? "", detail: "unreadable helper reply")
        }
        guard decoded.map(\.targetPath) == targets else {
            throw .writeFailed(path: targets.first ?? "", detail: "helper reply does not match the request")
        }
        return decoded.map { CopyResult(bytes: $0.bytes, sha256: $0.sha256) }
    }

    static func map(_ error: HelperConnectionError) -> MacselectError {
        switch error {
        case .unavailable(let detail):
            logger.error("Helper unavailable: \(detail, privacy: .public)")
            return .helperNotInstalled
        case .rejected(let failure):
            return map(failure)
        }
    }

    static func map(_ failure: HelperFailure) -> MacselectError {
        logger.error(
            "Helper failure \(failure.code.rawValue): \(failure.detail, privacy: .private) \(failure.path, privacy: .private)"
        )
        switch failure.code {
        case .callerRejected, .pathNotAllowlisted, .notAMacselectImage, .invalidRequest:
            return .helperRejected(path: failure.path)
        case .copyFailed:
            return .writeFailed(path: failure.path, detail: failure.detail)
        }
    }
}
