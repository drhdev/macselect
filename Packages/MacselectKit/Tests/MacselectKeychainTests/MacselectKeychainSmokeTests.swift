import Testing

@testable import MacselectKeychain

@Test func moduleLinks() {
    #expect(String(describing: MacselectKeychainModule.self) == "MacselectKeychainModule")
}
