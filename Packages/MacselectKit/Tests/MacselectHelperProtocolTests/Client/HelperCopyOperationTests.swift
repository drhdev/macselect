import Darwin
import Foundation
import MacselectTestSupport
import Synchronization
import Testing

@testable import MacselectHelperProtocol

/// Runs the full helper check and copy chain inside an own test folder. The folder `mount` stands in for
/// the mounted image; the mount policy itself is covered by `MountedImagePolicyTests`.
@Suite("HelperCopyOperation")
struct HelperCopyOperationTests {
    /// Accepts every mount and records what it was asked.
    final class AcceptingChecks: HelperCopyChecking {
        let allowlist: HelperAllowlist
        let rejectMount: Bool
        let seen = Mutex<[MountFacts]>([])

        init(allowlist: [String], rejectMount: Bool = false) {
            self.allowlist = HelperAllowlist(paths: allowlist)
            self.rejectMount = rejectMount
        }

        func loadAllowlist() throws(HelperFailure) -> HelperAllowlist { allowlist }

        func checkMount(_ facts: MountFacts, callerUID: uid_t) throws(HelperFailure) {
            seen.withLock { $0.append(facts) }
            if rejectMount { throw HelperFailure(.notAMacselectImage, path: facts.openedPath) }
        }
    }

    /// Test layout: `allowed/` (allowlisted), `outside/` (not allowlisted), `mount/` (target image).
    struct Layout {
        let root: String

        var allowed: String { root + "/allowed" }
        var outside: String { root + "/outside" }
        var mount: String { root + "/mount" }

        static func make(in folder: URL) throws -> Layout {
            let root = SourceAuthorization.realPath(folder.path(percentEncoded: false)) ?? folder.path()
            let layout = Layout(root: root)
            for path in [layout.allowed, layout.outside, layout.mount] {
                try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false)
            }
            return layout
        }

        func write(_ text: String, to path: String) throws {
            try Data(text.utf8).write(to: URL(filePath: path))
        }

        func read(_ path: String) throws -> String {
            String(decoding: try Data(contentsOf: URL(filePath: path)), as: UTF8.self)
        }
    }

    private static let helloSHA256 = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"

    private func run(_ layout: Layout, sources: [String], targets: [String], checks: AcceptingChecks? = nil)
        throws(HelperFailure) -> [HelperCopyResult]
    {
        let operation = HelperCopyOperation(checks: checks ?? AcceptingChecks(allowlist: [layout.allowed]))
        return try operation.run(sourcePaths: sources, targetPaths: targets, mountPoint: layout.mount, callerUID: 501)
    }

    @Test func copiesAllowlistedFilesWithSizeAndHash() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("hello", to: layout.allowed + "/hosts")
            try layout.write("second", to: layout.allowed + "/other")
            let checks = AcceptingChecks(allowlist: [layout.allowed])
            let results = try run(
                layout, sources: [layout.allowed + "/hosts", layout.allowed + "/other"],
                targets: ["System/etc/hosts", "other"], checks: checks)
            #expect(results.map(\.targetPath) == ["System/etc/hosts", "other"])
            #expect(results[0] == HelperCopyResult(targetPath: "System/etc/hosts", bytes: 5, sha256: Self.helloSHA256))
            #expect(try layout.read(layout.mount + "/System/etc/hosts") == "hello")
            #expect(try layout.read(layout.mount + "/other") == "second")
            #expect(checks.seen.withLock { $0.map(\.openedPath) } == [layout.mount])
        }
    }

    @Test func refusesTheWholeRequestWhenOneSourceIsNotAllowlisted() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("ok", to: layout.allowed + "/a")
            try layout.write("secret", to: layout.outside + "/b")
            #expect(
                throws: HelperFailure(.pathNotAllowlisted, path: layout.outside + "/b", detail: "not on the allowlist")
            ) {
                try run(layout, sources: [layout.allowed + "/a", layout.outside + "/b"], targets: ["a", "b"])
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: layout.mount).isEmpty)
        }
    }

    @Test func refusesALinkThatLeavesTheAllowlistedFolder() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("secret", to: layout.outside + "/secret")
            try FileManager.default.createSymbolicLink(
                atPath: layout.allowed + "/link", withDestinationPath: layout.outside + "/secret")
            #expect(throws: HelperFailure.self) { try run(layout, sources: [layout.allowed + "/link"], targets: ["x"]) }
            #expect(!FileManager.default.fileExists(atPath: layout.mount + "/x"))
        }
    }

    @Test func neverFollowsALinkedFolderInsideTheImage() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("hello", to: layout.allowed + "/hosts")
            // The user controls the image content and plants a link to a folder root would write into.
            try FileManager.default.createSymbolicLink(
                atPath: layout.mount + "/evil", withDestinationPath: layout.outside)
            #expect(throws: HelperFailure.self) {
                try run(layout, sources: [layout.allowed + "/hosts"], targets: ["evil/hosts"])
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: layout.outside).isEmpty)
        }
    }

    @Test func replacesALinkedTargetFileInsteadOfWritingThroughIt() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("hello", to: layout.allowed + "/hosts")
            try layout.write("untouched", to: layout.outside + "/victim")
            try FileManager.default.createSymbolicLink(
                atPath: layout.mount + "/hosts", withDestinationPath: layout.outside + "/victim")
            _ = try run(layout, sources: [layout.allowed + "/hosts"], targets: ["hosts"])
            #expect(try layout.read(layout.outside + "/victim") == "untouched")
            #expect(try layout.read(layout.mount + "/hosts") == "hello")
            #expect(FileOwnership.of(path: layout.mount + "/hosts")?.kind == .regularFile)
        }
    }

    @Test func replacesAnExistingFileAndRefusesAFolderAsTarget() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("hello", to: layout.allowed + "/hosts")
            try layout.write("old content that is longer", to: layout.mount + "/hosts")
            _ = try run(layout, sources: [layout.allowed + "/hosts"], targets: ["hosts"])
            #expect(try layout.read(layout.mount + "/hosts") == "hello")

            try FileManager.default.createDirectory(atPath: layout.mount + "/dir", withIntermediateDirectories: false)
            #expect(throws: HelperFailure.self) {
                try run(layout, sources: [layout.allowed + "/hosts"], targets: ["dir"])
            }
        }
    }

    @Test func refusesHardLinkedAndNonRegularSources() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("secret", to: layout.outside + "/secret")
            #expect(link(layout.outside + "/secret", layout.allowed + "/hardlink") == 0)
            try FileManager.default.createDirectory(atPath: layout.allowed + "/sub", withIntermediateDirectories: false)
            for source in [layout.allowed + "/hardlink", layout.allowed + "/sub"] {
                #expect(throws: HelperFailure.self) { try run(layout, sources: [source], targets: ["x"]) }
            }
            #expect(!FileManager.default.fileExists(atPath: layout.mount + "/x"))
        }
    }

    @Test func stopsBeforeCopyingWhenTheMountIsRejected() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("hello", to: layout.allowed + "/hosts")
            let checks = AcceptingChecks(allowlist: [layout.allowed], rejectMount: true)
            #expect(throws: HelperFailure(.notAMacselectImage, path: layout.mount)) {
                try run(layout, sources: [layout.allowed + "/hosts"], targets: ["hosts"], checks: checks)
            }
            #expect(!FileManager.default.fileExists(atPath: layout.mount + "/hosts"))
        }
    }

    @Test func refusesAMountPointThatIsALink() async throws {
        try await TestDirectory.with { folder in
            let layout = try Layout.make(in: folder)
            try layout.write("hello", to: layout.allowed + "/hosts")
            try FileManager.default.createSymbolicLink(
                atPath: layout.root + "/linked", withDestinationPath: layout.mount)
            let operation = HelperCopyOperation(checks: AcceptingChecks(allowlist: [layout.allowed]))
            #expect(throws: HelperFailure.self) {
                try operation.run(
                    sourcePaths: [layout.allowed + "/hosts"], targetPaths: ["hosts"],
                    mountPoint: layout.root + "/linked",
                    callerUID: 501)
            }
        }
    }

    @Test func encodesResultsAsJSON() throws {
        let results = [HelperCopyResult(targetPath: "a", bytes: 1, sha256: "00")]
        let data = try HelperCopyOperation.encode(results)
        #expect(try JSONDecoder().decode([HelperCopyResult].self, from: data) == results)
    }
}
