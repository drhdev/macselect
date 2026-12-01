import Foundation
import Synchronization
import os

/// Talks to the installed helper over `NSXPCConnection` (Mach service, `.privileged`).
///
/// Every call opens a fresh connection that is invalidated afterwards, so nothing stays open while idle.
/// The connection demands a code signing requirement from the helper as well
/// (`CodeSigningIdentity.requirement`), so the app never sends paths to an impostor service.
public struct XPCHelperConnector: HelperConnecting {
    private static let logger = Logger(subsystem: "local.macselect", category: "HelperClient")

    /// How long `version()` waits for an answer.
    public static let versionTimeout: Duration = .seconds(5)

    private let machServiceName: String
    private let helperRequirement: String?

    /// Creates the connector.
    /// - Parameters:
    ///   - configuration: release or development names.
    ///   - executable: the running program, used to find the helper binary in the same app bundle.
    public init(configuration: HelperConfiguration, executable: URL? = Bundle.main.executableURL) {
        machServiceName = configuration.machServiceName
        let helperBinaries =
            executable.flatMap(AppBundleLayout.enclosingAppBundle(ofExecutable:))
            .map { [$0.appending(path: AppBundleLayout.helperPath)] } ?? []
        helperRequirement = CodeSigningIdentity.requirement(
            forCounterpart: [configuration.helperIdentifier], counterpartBinaries: helperBinaries)
    }

    public func version() async throws(HelperConnectionError) -> String {
        try await call(timeout: Self.versionTimeout) { helper in await helper.version() }
    }

    public func copyAllowlisted(sourcePaths: [String], targetPaths: [String], mountPoint: String)
        async throws(HelperConnectionError) -> Data
    {
        try await call(timeout: nil) { helper in
            try await helper.copyAllowlisted(
                sourcePaths: sourcePaths, targetPaths: targetPaths, intoMountedImage: mountPoint)
        }
    }

    // MARK: - Connection

    private func call<Value: Sendable>(
        timeout: Duration?, _ body: @escaping @Sendable (any HelperXPCProtocol) async throws -> Value
    ) async throws(HelperConnectionError) -> Value {
        guard let helperRequirement else {
            Self.logger.error("No code signing requirement for the helper; refusing to connect")
            throw .unavailable(detail: "no code signing requirement")
        }
        let connection = NSXPCConnection(machServiceName: machServiceName, options: .privileged)
        connection.remoteObjectInterface = HelperXPCInterface.make()
        connection.setCodeSigningRequirement(helperRequirement)
        connection.resume()
        defer { connection.invalidate() }

        let gate = ResumeGate<Value>()
        do {
            return try await withCheckedThrowingContinuation { continuation in
                gate.install(continuation)
                let proxy = connection.remoteObjectProxyWithErrorHandler { error in gate.resume(throwing: error) }
                guard let typed = proxy as? any HelperXPCProtocol else {
                    gate.resume(throwing: HelperConnectionError.unavailable(detail: "unexpected proxy"))
                    return
                }
                // NSXPC proxies are thread-safe; the proxy is only used by this one task.
                nonisolated(unsafe) let helper = typed
                Task {
                    do {
                        gate.resume(returning: try await body(helper))
                    } catch {
                        gate.resume(throwing: error)
                    }
                }
                if let timeout {
                    Task {
                        try? await Task.sleep(for: timeout, tolerance: .seconds(1))
                        gate.resume(throwing: HelperConnectionError.unavailable(detail: "no answer"))
                    }
                }
            }
        } catch {
            throw Self.map(error)
        }
    }

    static func map(_ error: any Error) -> HelperConnectionError {
        if let error = error as? HelperConnectionError { return error }
        if let failure = HelperFailure(error) { return .rejected(failure) }
        let nsError = error as NSError
        return .unavailable(detail: "\(nsError.domain) \(nsError.code)")
    }
}

/// Resumes a continuation exactly once, whichever of reply, connection error or timeout comes first.
private final class ResumeGate<Value: Sendable>: Sendable {
    private let continuation = Mutex<CheckedContinuation<Value, any Error>?>(nil)

    func install(_ continuation: CheckedContinuation<Value, any Error>) {
        self.continuation.withLock { $0 = continuation }
    }

    func resume(returning value: Value) {
        take()?.resume(returning: value)
    }

    func resume(throwing error: any Error) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<Value, any Error>? {
        continuation.withLock { stored in
            let taken = stored
            stored = nil
            return taken
        }
    }
}
