import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectHelperProtocol

/// Stage 2 / Phase T step T3: talks to a development helper installed by `SMAppService` or by
/// `scripts/helper-install.sh --dev`. Runs only via `scripts/test-env/run-system-tests.sh`; it creates nothing
/// in the system itself (installing the helper and mounting a test image are separate, ledgered steps).
@Suite(.tags(.system), .enabled(if: SystemTests.isEnabled))
struct HelperSystemTests {
    @Test func installedHelperAnswersWithTheCurrentVersion() async throws {
        let connector = XPCHelperConnector(configuration: .development)
        #expect(try await connector.version() == HelperConfiguration.protocolVersion)
    }

    /// A folder that is not a mounted image must be refused by the real helper.
    @Test func realHelperRefusesAPlainFolder() async throws {
        try await TestDirectory.with { folder in
            let connector = XPCHelperConnector(configuration: .development)
            await #expect(throws: HelperConnectionError.self) {
                _ = try await connector.copyAllowlisted(
                    sourcePaths: ["/etc/hosts"], targetPaths: ["hosts"], mountPoint: folder.path(percentEncoded: false))
            }
        }
    }

    /// The mount inspector reads facts of the real boot volume without changing anything.
    @Test func inspectorRefusesTheBootVolume() throws {
        let mount = try MountInspector.open("/")
        #expect(throws: HelperFailure.self) { try MountedImagePolicy.check(mount.facts, callerUID: getuid()) }
    }
}
