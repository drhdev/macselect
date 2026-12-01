import Foundation

/// Gate for stage-2 tests: `@Test(.tags(.system), .enabled(if: SystemTests.isEnabled))`.
/// Only `scripts/test-env/run-system-tests.sh` sets both variables; `check.sh` never does.
///
/// This module is linked into the app for previews, so it does not import `Testing`. Each test target
/// with stage-2 tests declares the `system` tag in its own `Tags.swift`.
public enum SystemTests {
    public static var isEnabled: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["MACSELECT_SYSTEM_TESTS"] == "1" && environment["MACSELECT_TEST_LEDGER"] != nil
    }

    /// The ledger file every stage-2 test writes to before creating anything in the system.
    public static var ledgerURL: URL? {
        ProcessInfo.processInfo.environment["MACSELECT_TEST_LEDGER"].map { URL(filePath: $0) }
    }
}
