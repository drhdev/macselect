import Testing

@testable import MacselectEngine

@Test func moduleLinks() {
    #expect(String(describing: MacselectEngineModule.self) == "MacselectEngineModule")
}
