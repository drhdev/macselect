import Testing

@testable import MacselectDiskImage

@Test func moduleLinks() {
    #expect(String(describing: MacselectDiskImageModule.self) == "MacselectDiskImageModule")
}
