import Testing

@testable import MacselectHelperProtocol

@Suite("HelperCopyRequest")
struct HelperCopyRequestTests {
    @Test func decodesAValidRequest() throws {
        let request = try HelperCopyRequest(
            sourcePaths: ["/etc/hosts", "/private/etc/ssh/sshd_config"],
            targetPaths: ["hosts", "System/ssh/sshd_config"], mountPoint: "/private/var/folders/x/Mounts/dmg.ab12")
        #expect(request.items.map(\.targetPath) == ["hosts", "System/ssh/sshd_config"])
        #expect(request.items[1].targetComponents == ["System", "ssh", "sshd_config"])
        #expect(request.mountPoint == "/private/var/folders/x/Mounts/dmg.ab12")
    }

    @Test func rejectsEmptyOrMismatchedCounts() {
        #expect(throws: HelperFailure.self) {
            try HelperCopyRequest(sourcePaths: [], targetPaths: [], mountPoint: "/m")
        }
        #expect(throws: HelperFailure.self) {
            try HelperCopyRequest(sourcePaths: ["/etc/hosts"], targetPaths: [], mountPoint: "/m")
        }
    }

    @Test(arguments: ["etc/hosts", "/etc/../etc/hosts", "/etc//hosts", "/etc/./hosts", "/", "/etc/hosts\u{0}x"])
    func rejectsUncleanSources(_ source: String) {
        #expect(throws: HelperFailure.self) {
            try HelperCopyRequest(sourcePaths: [source], targetPaths: ["hosts"], mountPoint: "/m")
        }
    }

    @Test(arguments: ["", "/hosts", "../hosts", "a/../../hosts", "a//b", "./a", "a/"])
    func rejectsUncleanTargets(_ target: String) {
        #expect(throws: HelperFailure.self) {
            try HelperCopyRequest(sourcePaths: ["/etc/hosts"], targetPaths: [target], mountPoint: "/m")
        }
    }

    @Test(arguments: ["", "/", "relative", "/a/../b"])
    func rejectsUncleanMountPoints(_ mountPoint: String) {
        #expect(throws: HelperFailure.self) {
            try HelperCopyRequest(sourcePaths: ["/etc/hosts"], targetPaths: ["hosts"], mountPoint: mountPoint)
        }
    }

    @Test func rejectsDuplicateTargets() {
        #expect(throws: HelperFailure(.invalidRequest, path: "x", detail: "target appears twice")) {
            try HelperCopyRequest(sourcePaths: ["/etc/a", "/etc/b"], targetPaths: ["x", "x"], mountPoint: "/m")
        }
    }

    @Test func rejectsTooManyItems() {
        let count = HelperCopyRequest.maximumItemCount + 1
        let sources = (0..<count).map { "/etc/f\($0)" }
        let targets = (0..<count).map { "f\($0)" }
        #expect(throws: HelperFailure.self) {
            try HelperCopyRequest(sourcePaths: sources, targetPaths: targets, mountPoint: "/m")
        }
    }
}
