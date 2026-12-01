import Foundation
import MacselectModel
import MacselectPorts
import Synchronization
import Testing

@testable import MacselectHelperProtocol

@Suite("XPCPrivilegedFileReader")
struct XPCPrivilegedFileReaderTests {
    // MARK: Fakes

    final class FakeRegistrar: HelperServiceRegistering {
        let current: HelperRegistrationStatus
        let calls = Mutex<[String]>([])

        init(_ status: HelperRegistrationStatus = .notRegistered) {
            current = status
        }

        func status() -> HelperRegistrationStatus { current }
        func register() throws(MacselectError) { calls.withLock { $0.append("register") } }
        func unregister() async throws(MacselectError) { calls.withLock { $0.append("unregister") } }
    }

    final class FakeConnector: HelperConnecting {
        let versionResult: Result<String, HelperConnectionError>
        let copyResult: @Sendable ([String], [String], String) -> Result<Data, HelperConnectionError>
        let requests = Mutex<[[String]]>([])

        init(
            version: Result<String, HelperConnectionError> = .success(HelperConfiguration.protocolVersion),
            copy: @escaping @Sendable ([String], [String], String) -> Result<Data, HelperConnectionError> = {
                _, targets, _ in .success(FakeConnector.reply(for: targets))
            }
        ) {
            versionResult = version
            copyResult = copy
        }

        func version() async throws(HelperConnectionError) -> String { try versionResult.get() }

        func copyAllowlisted(sourcePaths: [String], targetPaths: [String], mountPoint: String)
            async throws(HelperConnectionError) -> Data
        {
            requests.withLock { $0.append(sourcePaths) }
            return try copyResult(sourcePaths, targetPaths, mountPoint).get()
        }

        static func reply(for targets: [String]) -> Data {
            let results = targets.map { HelperCopyResult(targetPath: $0, bytes: 3, sha256: "abc") }
            return (try? JSONEncoder().encode(results)) ?? Data()
        }
    }

    /// Records requests including what went to stdin.
    final class StdinRecordingRunner: ProcessRunning {
        let exitCode: Int32
        let recorded = Mutex<[(executable: String, arguments: [String], input: Data)]>([])

        init(exitCode: Int32 = 0) {
            self.exitCode = exitCode
        }

        func run(_ request: ProcessRequest) async throws(MacselectError) -> ProcessResult {
            let input = request.standardInput?.withUnsafeBytes { Data($0) } ?? Data()
            recorded.withLock {
                $0.append((request.executable.path(percentEncoded: false), request.arguments, input))
            }
            return ProcessResult(exitCode: exitCode, standardOutput: Data(), standardError: Data("denied".utf8))
        }
    }

    private static let image = MountedImage(
        imageURL: URL(filePath: "/tmp/x.sparseimage"), mountPoint: URL(filePath: "/private/tmp/Mounts/dmg.1"),
        devicePath: "/dev/disk9")

    private func reader(
        registrar: FakeRegistrar = FakeRegistrar(), connector: FakeConnector = FakeConnector(),
        runner: StdinRecordingRunner = StdinRecordingRunner()
    ) -> XPCPrivilegedFileReader {
        XPCPrivilegedFileReader(
            configuration: .development, registrar: registrar, connector: connector, processRunner: runner)
    }

    // MARK: Status

    @Test func reportsStatus() async {
        #expect(await reader().helperStatus() == .installed(version: HelperConfiguration.protocolVersion))
        #expect(await reader(registrar: FakeRegistrar(.requiresApproval)).helperStatus() == .requiresApproval)
        let old = FakeConnector(version: .success("0"))
        #expect(await reader(connector: old).helperStatus() == .outdated(version: "0"))
        let missing = FakeConnector(version: .failure(.unavailable(detail: "4099")))
        #expect(await reader(connector: missing).helperStatus() == .notInstalled)
    }

    @Test func forwardsRegistration() async throws {
        let registrar = FakeRegistrar()
        let reader = reader(registrar: registrar)
        try await reader.registerHelper()
        try await reader.unregisterHelper()
        #expect(registrar.calls.withLock { $0 } == ["register", "unregister"])
    }

    // MARK: Allowlist

    @Test func writesTheAllowlistThroughAuthopenStdin() async throws {
        let runner = StdinRecordingRunner()
        try await reader(runner: runner).updateAllowlist([URL(filePath: "/etc/ssh/"), URL(filePath: "/etc/hosts")])
        let call = try #require(runner.recorded.withLock { $0.first })
        #expect(call.executable == "/usr/libexec/authopen")
        #expect(call.arguments == ["-c", "-m", "0644", "-w", HelperConstants.developmentAllowlistPath])
        let written = try AllowlistFile.decode(call.input, path: "stdin")
        #expect(written.paths == ["/etc/hosts", "/etc/ssh"])
    }

    @Test func allowlistNeedsARunningHelperAndApproval() async {
        let missing = FakeConnector(version: .failure(.unavailable(detail: "")))
        await #expect(throws: MacselectError.helperNotInstalled) {
            try await reader(connector: missing).updateAllowlist([URL(filePath: "/etc/hosts")])
        }
        await #expect(throws: MacselectError.processFailed(executable: "authopen", exitCode: 1, detail: "denied")) {
            try await reader(runner: StdinRecordingRunner(exitCode: 1)).updateAllowlist([URL(filePath: "/etc/hosts")])
        }
    }

    // MARK: Copy

    @Test func copiesAndMapsResults() async throws {
        let connector = FakeConnector()
        let items = [
            PrivilegedCopyItem(source: URL(filePath: "/etc/hosts"), targetPath: "System/hosts"),
            PrivilegedCopyItem(source: URL(filePath: "/etc/ssh/sshd_config"), targetPath: "sshd_config"),
        ]
        let results = try await reader(connector: connector).copy(items, into: Self.image)
        #expect(results == [CopyResult(bytes: 3, sha256: "abc"), CopyResult(bytes: 3, sha256: "abc")])
        #expect(connector.requests.withLock { $0 } == [["/etc/hosts", "/etc/ssh/sshd_config"]])
        #expect(try await reader(connector: connector).copy([], into: Self.image).isEmpty)
    }

    @Test func rejectsBadRequestsBeforeSending() async {
        let connector = FakeConnector()
        let bad = [PrivilegedCopyItem(source: URL(filePath: "/etc/hosts"), targetPath: "../escape")]
        await #expect(throws: MacselectError.helperRejected(path: "../escape")) {
            try await reader(connector: connector).copy(bad, into: Self.image)
        }
        #expect(connector.requests.withLock { $0.isEmpty })
    }

    @Test func mapsHelperFailures() async {
        let item = [PrivilegedCopyItem(source: URL(filePath: "/etc/hosts"), targetPath: "hosts")]
        let cases: [(HelperConnectionError, MacselectError)] = [
            (.unavailable(detail: "invalid"), .helperNotInstalled),
            (.rejected(HelperFailure(.pathNotAllowlisted, path: "/etc/hosts")), .helperRejected(path: "/etc/hosts")),
            (.rejected(HelperFailure(.notAMacselectImage, path: "/m")), .helperRejected(path: "/m")),
            (.rejected(HelperFailure(.callerRejected)), .helperRejected(path: "")),
            (
                .rejected(HelperFailure(.copyFailed, path: "hosts", detail: "full")),
                .writeFailed(path: "hosts", detail: "full")
            ),
        ]
        for (failure, expected) in cases {
            let connector = FakeConnector(copy: { _, _, _ in .failure(failure) })
            await #expect(throws: expected) { try await reader(connector: connector).copy(item, into: Self.image) }
        }
    }

    @Test func refusesAReplyThatDoesNotMatchTheRequest() async {
        let item = [PrivilegedCopyItem(source: URL(filePath: "/etc/hosts"), targetPath: "hosts")]
        let wrong = FakeConnector(copy: { _, _, _ in .success(FakeConnector.reply(for: ["other"])) })
        let garbage = FakeConnector(copy: { _, _, _ in .success(Data("x".utf8)) })
        for connector in [wrong, garbage] {
            await #expect(throws: MacselectError.self) {
                try await reader(connector: connector).copy(item, into: Self.image)
            }
        }
    }

    @Test func splitsLargeRequests() async throws {
        let connector = FakeConnector()
        let count = HelperCopyRequest.maximumItemCount + 5
        let items = (0..<count).map { PrivilegedCopyItem(source: URL(filePath: "/etc/f\($0)"), targetPath: "f\($0)") }
        let results = try await reader(connector: connector).copy(items, into: Self.image)
        #expect(results.count == count)
        #expect(connector.requests.withLock { $0.map(\.count) } == [HelperCopyRequest.maximumItemCount, 5])
    }

    @Test func connectorMapsErrors() {
        let failure = HelperFailure(.copyFailed, path: "x")
        #expect(XPCHelperConnector.map(failure.nsError) == .rejected(failure))
        #expect(
            XPCHelperConnector.map(NSError(domain: NSCocoaErrorDomain, code: 4099))
                == .unavailable(detail: "NSCocoaErrorDomain 4099"))
    }
}
