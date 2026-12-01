import Testing

@testable import MacselectHelperProtocol

@Suite("SourceAuthorization")
struct SourceAuthorizationTests {
    /// `/etc` is a link to `/private/etc`; `/private/etc/ssh/evil` points to `/private/etc/master.passwd`.
    private static let links: [String: String] = [
        "/etc/hosts": "/private/etc/hosts",
        "/etc/ssh": "/private/etc/ssh",
        "/private/etc/hosts": "/private/etc/hosts",
        "/private/etc/ssh": "/private/etc/ssh",
        "/private/etc/ssh/sshd_config": "/private/etc/ssh/sshd_config",
        "/etc/ssh/sshd_config": "/private/etc/ssh/sshd_config",
        "/private/etc/ssh/evil": "/private/etc/master.passwd",
    ]
    private let authorization = SourceAuthorization(
        allowlist: HelperAllowlist(paths: ["/etc/hosts", "/etc/ssh"]), resolve: { links[$0] })

    @Test func resolvesAllowlistEntries() {
        #expect(authorization.resolvedAllowlist.paths == ["/private/etc/hosts", "/private/etc/ssh"])
    }

    @Test(arguments: ["/etc/hosts", "/private/etc/hosts", "/etc/ssh/sshd_config", "/private/etc/ssh/sshd_config"])
    func allowsPathsByTheirRealLocation(_ path: String) throws {
        let resolved = try authorization.authorize(path)
        #expect(resolved.hasPrefix("/private/etc/"))
    }

    @Test func rejectsLinkThatLeavesTheAllowlist() {
        #expect(
            throws: HelperFailure(.pathNotAllowlisted, path: "/private/etc/ssh/evil", detail: "not on the allowlist")
        ) {
            try authorization.authorize("/private/etc/ssh/evil")
        }
    }

    @Test func rejectsMissingAndUncleanPaths() {
        #expect(throws: HelperFailure(.copyFailed, path: "/etc/ssh/missing", detail: "source does not exist")) {
            try authorization.authorize("/etc/ssh/missing")
        }
        #expect(throws: HelperFailure.self) { try authorization.authorize("/etc/ssh/../sudoers") }
        #expect(throws: HelperFailure.self) { try authorization.authorize("etc/hosts") }
    }

    @Test func realPathResolvesTheSystemLink() {
        #expect(SourceAuthorization.realPath("/etc") == "/private/etc")
        #expect(SourceAuthorization.realPath("/macselect-does-not-exist") == nil)
    }
}
