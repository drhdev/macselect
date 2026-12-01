import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDiskImage

/// Stage 1 covers only the checks that happen before a process is started.
@Suite("SystemProcessRunner")
struct SystemProcessRunnerTests {
    @Test func relativeExecutableIsRejectedWithoutLaunching() async throws {
        let relative = try #require(URL(string: "hdiutil"))
        let request = ProcessRequest(executable: relative, arguments: ["info"])
        await #expect(
            throws: MacselectError.processFailed(
                executable: request.executable.path(percentEncoded: false), exitCode: -1,
                detail: "The program path must be absolute.")
        ) {
            _ = try await SystemProcessRunner().run(request)
        }
    }

    @Test func nonFileURLIsRejected() {
        let url = URL(string: "https://example.com/usr/bin/hdiutil") ?? URL(filePath: "relative")
        #expect(!SystemProcessRunner.isAbsoluteFileURL(url))
        #expect(SystemProcessRunner.isAbsoluteFileURL(URL(filePath: "/usr/bin/hdiutil")))
    }

    @Test func cancelledCallerNeverLaunches() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await SystemProcessRunner().run(
                ProcessRequest(executable: URL(filePath: "/usr/bin/false"), arguments: []))
        }
        await #expect(throws: MacselectError.cancelled) { try await task.value }
    }

    @Test func passphraseFramingRejectsEmptyPassphrase() {
        #expect(throws: MacselectError.passwordMissing) { _ = try PassphraseInput.make([SecretData("")]) }
        #expect(throws: Never.self) { _ = try PassphraseInput.make([]) }
    }
}

/// Stage 2: starts real processes. Disabled unless `SystemTests.isEnabled` (Phase T only).
@Suite("SystemProcessRunner (system)", .tags(.system), .enabled(if: SystemTests.isEnabled))
struct SystemProcessRunnerSystemTests {
    @Test func standardInputReachesTheProcess() async throws {
        let result = try await SystemProcessRunner().run(
            ProcessRequest(executable: URL(filePath: "/bin/cat"), arguments: [], standardInput: SecretData("abc")))
        #expect(result.exitCode == 0)
        #expect(result.standardOutput == Data("abc".utf8))
    }

    @Test func exitCodeAndErrorOutputAreReturned() async throws {
        let result = try await SystemProcessRunner().run(
            ProcessRequest(executable: URL(filePath: "/bin/ls"), arguments: ["/macselect-test-does-not-exist"]))
        #expect(result.exitCode != 0)
        #expect(!result.standardError.isEmpty)
    }

    @Test func cancellationTerminatesTheProcess() async throws {
        let clock = ContinuousClock()
        let start = clock.now
        let task = Task {
            _ = try await SystemProcessRunner().run(
                ProcessRequest(executable: URL(filePath: "/bin/sleep"), arguments: ["30"], lowPriority: true))
        }
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        await #expect(throws: MacselectError.cancelled) { try await task.value }
        #expect(clock.now - start < .seconds(10))
    }
}
