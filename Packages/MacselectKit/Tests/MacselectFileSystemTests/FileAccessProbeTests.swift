import Darwin
import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectFileSystem

@Suite struct FileAccessProbeTests {
    typealias Observation = FileAccessProbe.Observation

    // MARK: Classification

    @Test(arguments: [
        (Observation(openError: nil, ownerID: 0, flags: UInt32(SF_RESTRICTED)), uid_t(501), FileAccess.readable),
        (Observation(openError: EPERM, ownerID: 501, flags: 0), 501, .needsFullDiskAccess),
        (Observation(openError: EACCES, ownerID: 0, flags: 0), 501, .needsRoot),
        (Observation(openError: EACCES, ownerID: 0, flags: 0), 0, .noAccess),
        (Observation(openError: EACCES, ownerID: 502, flags: 0), 501, .noAccess),
        (Observation(openError: EPERM, ownerID: 0, flags: UInt32(SF_RESTRICTED)), 0, .systemProtected),
        (Observation(openError: EACCES, ownerID: 0, flags: UInt32(SF_RESTRICTED)), 501, .systemProtected),
        (Observation(openError: EIO, ownerID: 501, flags: 0), 501, .noAccess),
    ])
    func classification(observation: Observation, currentUserID: uid_t, expected: FileAccess) {
        #expect(FileAccessProbe.classify(observation, currentUserID: currentUserID) == expected)
    }

    // MARK: Probing real files

    @Test func probeReportsReadableMissingAndLockedFiles() async throws {
        try await TestDirectory.with { directory in
            let readable = try TestFiles.file("open.txt", in: directory, contents: "x")
            let locked = try TestFiles.file("locked.txt", in: directory, contents: "x")
            try TestFiles.setPermissions(0o000, of: locked)
            defer { try? TestFiles.setPermissions(0o600, of: locked) }

            #expect(FileAccessProbe.probe(path: readable.path(percentEncoded: false)) == .readable)
            #expect(FileAccessProbe.probe(path: locked.path(percentEncoded: false)) == .noAccess)
            #expect(FileAccessProbe.probe(path: directory.appending(path: "gone").path(percentEncoded: false)) == nil)
        }
    }

    @Test func probeTreatsLinksAsReadableUnlessFollowed() async throws {
        try await TestDirectory.with { directory in
            let link = directory.appending(path: "dangling").path(percentEncoded: false)
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "nowhere")

            #expect(FileAccessProbe.probe(path: link) == .readable)
            #expect(FileAccessProbe.probe(path: link, followsLinks: true) == nil)
        }
    }

    // MARK: Error mapping

    @Test func posixErrorsMapToDomainErrors() {
        #expect(FileSystemFailure.error(errno: ENOENT, path: "/a", operation: .read) == .sourceMissing(path: "/a"))
        #expect(FileSystemFailure.error(errno: EACCES, path: "/a", operation: .read) == .accessDenied(path: "/a"))
        #expect(
            FileSystemFailure.error(errno: EPERM, path: "/a", operation: .read) == .fullDiskAccessRequired(path: "/a"))
        #expect(FileSystemFailure.error(errno: ECANCELED, path: "/a", operation: .write) == .cancelled)
        guard
            case .writeFailed(let path, let detail) = FileSystemFailure.error(
                errno: ENOSPC, path: "/a", operation: .write)
        else {
            Issue.record("ENOSPC should be a write failure")
            return
        }
        #expect(path == "/a")
        #expect(!detail.isEmpty)
    }

    @Test func foundationErrorsUnwrapTheirPOSIXCode() {
        let underlying = NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))
        let cocoa = NSError(
            domain: NSCocoaErrorDomain, code: CocoaError.fileReadUnknown.rawValue,
            userInfo: [NSUnderlyingErrorKey: underlying])

        #expect(FileSystemFailure.posixCode(of: cocoa) == EACCES)
        #expect(FileSystemFailure.error(cocoa, path: "/a", operation: .read) == .accessDenied(path: "/a"))
        #expect(
            FileSystemFailure.error(CocoaError(.fileNoSuchFile), path: "/a", operation: .read)
                == .sourceMissing(path: "/a"))
        guard case .writeFailed = FileSystemFailure.error(CocoaError(.fileNoSuchFile), path: "/a", operation: .write)
        else {
            Issue.record("A missing parent while writing is a write failure")
            return
        }
    }
}
