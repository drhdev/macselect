import MacselectPorts
import Testing

@Suite("Run activity port")
struct RunActivityTests {
    @Test("NoRunActivity hands out a token that can be ended")
    func noActivity() async {
        let activity: any RunActivityAsserting = NoRunActivity()
        let token = await activity.beginActivity(reason: "test", userInitiated: true)
        await token.end()
    }
}
