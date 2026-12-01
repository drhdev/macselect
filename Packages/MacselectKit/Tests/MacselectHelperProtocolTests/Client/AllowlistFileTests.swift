import Darwin
import Foundation
import MacselectTestSupport
import Testing

@testable import MacselectHelperProtocol

@Suite("AllowlistFile")
struct AllowlistFileTests {
    private let rootFile = FileOwnership(ownerUID: 0, permissions: 0o644, kind: .regularFile)
    private let rootFolder = FileOwnership(ownerUID: 0, permissions: 0o755, kind: .directory)
    private let path = "/Library/Application Support/macselect/allowlist.json"

    // MARK: Ownership

    @Test func acceptsRootOwnedFileAndFolders() throws {
        try AllowlistFile.checkOwnership(
            file: rootFile, ancestors: [rootFolder, rootFolder], trustedOwners: [0], path: path)
    }

    @Test func rejectsFileOwnedByUser() {
        var file = rootFile
        file.ownerUID = 501
        #expect(throws: HelperFailure.self) {
            try AllowlistFile.checkOwnership(file: file, ancestors: [rootFolder], trustedOwners: [0], path: path)
        }
    }

    @Test(arguments: [mode_t(0o664), 0o646, 0o666])
    func rejectsWritableByOthers(_ permissions: mode_t) {
        var file = rootFile
        file.permissions = permissions
        #expect(throws: HelperFailure.self) {
            try AllowlistFile.checkOwnership(file: file, ancestors: [rootFolder], trustedOwners: [0], path: path)
        }
    }

    @Test func rejectsWritableOrForeignFolder() {
        var writable = rootFolder
        writable.permissions = 0o777
        var foreign = rootFolder
        foreign.ownerUID = 501
        for folder in [writable, foreign] {
            #expect(throws: HelperFailure.self) {
                try AllowlistFile.checkOwnership(
                    file: rootFile, ancestors: [rootFolder, folder], trustedOwners: [0], path: path)
            }
        }
    }

    @Test func rejectsHardLinkedOrSpecialFile() {
        var linked = rootFile
        linked.linkCount = 2
        let link = FileOwnership(ownerUID: 0, permissions: 0o755, kind: .symbolicLink)
        for file in [linked, link] {
            #expect(throws: HelperFailure.self) {
                try AllowlistFile.checkOwnership(file: file, ancestors: [rootFolder], trustedOwners: [0], path: path)
            }
        }
    }

    // MARK: Content

    @Test func decodesAndNormalizesEntries() throws {
        let json = #"{"version":1,"paths":["/etc/hosts","/private/etc/ssh/","relative","/a/../b","/"]}"#
        let allowlist = try AllowlistFile.decode(Data(json.utf8), path: path)
        #expect(allowlist.paths == ["/etc/hosts", "/private/etc/ssh"])
    }

    @Test func rejectsInvalidContent() {
        let samples = [#"{"version":2,"paths":[]}"#, "not json", #"{"paths":["/etc/hosts"]}"#]
        for sample in samples {
            #expect(throws: HelperFailure.self) { try AllowlistFile.decode(Data(sample.utf8), path: path) }
        }
        #expect(throws: HelperFailure.self) {
            try AllowlistFile.decode(Data(count: AllowlistFile.maximumSize + 1), path: path)
        }
    }

    @Test func encodesSortedUniqueEntriesThatDecodeAgain() throws {
        let data = try AllowlistFile.encode(["/etc/b", "/etc/a/", "/etc/b"])
        #expect(try AllowlistFile.decode(data, path: path).paths == ["/etc/a", "/etc/b"])
        #expect(throws: HelperFailure.self) { try AllowlistFile.encode(["/etc/../etc/sudoers"]) }
        #expect(throws: HelperFailure.self) { try AllowlistFile.encode(["/"]) }
    }

    @Test func listsAncestors() {
        #expect(AllowlistFile.ancestorPaths(of: "/a/b/c.json") == ["/a/b", "/a", "/"])
    }

    // MARK: Loading from disk (Stage 1, own test folder)

    @Test func loadsFileOfTrustedOwner() async throws {
        try await TestDirectory.with { folder in
            let file = folder.appending(path: "allowlist.json")
            try Data(#"{"version":1,"paths":["/etc/hosts"]}"#.utf8).write(to: file)
            chmod(file.path(percentEncoded: false), 0o644)
            let path = Self.realPath(file)
            let trusted: Set<uid_t> = [0, getuid()]
            if Self.ancestorsAreTrusted(of: path, owners: trusted) {
                #expect(try AllowlistFile.load(from: path, trustedOwners: trusted).paths == ["/etc/hosts"])
            } else {
                // A shared temporary folder (sticky, world-writable) above the test folder is refused as well.
                #expect(throws: HelperFailure.self) { try AllowlistFile.load(from: path, trustedOwners: trusted) }
            }
            // The real helper trusts only root, so the same file is refused.
            #expect(throws: HelperFailure.self) { try AllowlistFile.load(from: Self.realPath(file)) }
        }
    }

    @Test func refusesSymbolicLinkAndWritableFile() async throws {
        try await TestDirectory.with { folder in
            let file = folder.appending(path: "real.json")
            try Data(#"{"version":1,"paths":["/etc/hosts"]}"#.utf8).write(to: file)
            chmod(file.path(percentEncoded: false), 0o644)
            let link = folder.appending(path: "allowlist.json")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
            let base = Self.realPath(folder)
            #expect(throws: HelperFailure.self) {
                try AllowlistFile.load(from: base + "/allowlist.json", trustedOwners: [0, getuid()])
            }
            chmod(file.path(percentEncoded: false), 0o666)
            #expect(throws: HelperFailure.self) {
                try AllowlistFile.load(from: base + "/real.json", trustedOwners: [0, getuid()])
            }
        }
    }

    static func ancestorsAreTrusted(of path: String, owners: Set<uid_t>) -> Bool {
        AllowlistFile.ancestorPaths(of: path).allSatisfy { ancestor in
            guard let facts = FileOwnership.of(path: ancestor) else { return false }
            return facts.kind == .directory && owners.contains(facts.ownerUID) && !facts.isWritableByOthers
        }
    }

    static func realPath(_ url: URL) -> String {
        SourceAuthorization.realPath(url.path(percentEncoded: false)) ?? url.path(percentEncoded: false)
    }
}
