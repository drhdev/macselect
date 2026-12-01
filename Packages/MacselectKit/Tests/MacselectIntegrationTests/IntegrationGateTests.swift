import MacselectTestSupport
import Testing

/// The integration suites in this target run only through `scripts/test-env/run-system-tests.sh`,
/// which sets the ledger; enabled system tests without a ledger would break the ledger rule.
@Suite struct IntegrationGateTests {
    @Test func enabledSystemTestsAlwaysHaveALedger() {
        if SystemTests.isEnabled { #expect(SystemTests.ledgerURL != nil) }
    }
}
