import Testing

@testable import MacselectPorts

@Suite("SecretData")
struct SecretDataTests {
    @Test func neverRevealsContent() {
        let secret = SecretData("hunter2")
        #expect(secret.description == "<secret>")
        #expect(String(describing: secret) == "<secret>")
        #expect(String(reflecting: secret) == "<secret>")
        #expect(!"\(secret)".contains("hunter2"))
        #expect(Mirror(reflecting: secret).children.isEmpty)
    }

    @Test func comparesContent() {
        #expect(SecretData("abc").matches(SecretData("abc")))
        #expect(!SecretData("abc").matches(SecretData("abd")))
        #expect(!SecretData("abc").matches(SecretData("abcd")))
    }

    @Test func exposesBytesOnlyInClosure() {
        let count = SecretData("äb").withUnsafeBytes { $0.count }
        #expect(count == 3)
    }
}
