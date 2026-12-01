import Testing

@testable import MacselectFileSystem

@Test func moduleLinks() {
    #expect(String(describing: MacselectFileSystemModule.self) == "MacselectFileSystemModule")
}
