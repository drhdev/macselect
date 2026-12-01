import MacselectPorts
import MacselectTestSupport
import ServiceManagement
import Testing

@testable import MacselectTriggers

@Suite("LoginItemManager")
struct LoginItemManagerTests {
    /// Stage 1: pure mapping, no call into ServiceManagement.
    @Test(arguments: [
        (SMAppService.Status.enabled, LoginItemStatus.enabled),
        (.notRegistered, .notRegistered),
        (.requiresApproval, .requiresApproval),
        (.notFound, .notFound),
    ])
    func mapsServiceStatus(service: SMAppService.Status, expected: LoginItemStatus) {
        #expect(LoginItemStatus(serviceStatus: service) == expected)
    }

    /// Stage 2: reads the real status only. Registration is never tested automatically; it is a manual step
    /// in Phase T3 with ledger and cleanup.
    @Test(.tags(.system), .enabled(if: SystemTests.isEnabled))
    func readsRealStatusWithoutRegistering() async {
        let status = await LoginItemManager().status()
        #expect([.enabled, .notRegistered, .requiresApproval, .notFound].contains(status))
    }
}
