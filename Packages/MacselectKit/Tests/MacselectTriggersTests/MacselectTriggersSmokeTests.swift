import Testing

@testable import MacselectTriggers

@Test func moduleLinks() {
    #expect(String(describing: MacselectTriggersModule.self) == "MacselectTriggersModule")
}
