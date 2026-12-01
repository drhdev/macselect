import Testing

@testable import MacselectHelperProtocol

@Suite("HelperAllowlist")
struct HelperAllowlistTests {
    private let allowlist = HelperAllowlist(paths: ["/etc/hosts", "/private/etc/ssh"])

    @Test(arguments: ["/etc/hosts", "/private/etc/ssh/sshd_config", "/private/etc/ssh"])
    func allowsListedPaths(_ path: String) {
        #expect(allowlist.allows(path))
    }

    @Test(arguments: ["/etc/hostsx", "/private/etc/sshd", "/private/etc/ssh/../sudoers", "etc/hosts", "/"])
    func rejectsOtherPaths(_ path: String) {
        #expect(!allowlist.allows(path))
    }
}
