import Foundation
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectFileSystem

@Suite struct LocalPermissionCheckerTests {
    @Test func oneReadableProbeMeansAccessIsGranted() async throws {
        try await TestDirectory.with { directory in
            let locked = try TestFiles.folder("Mail", in: directory)
            try TestFiles.setPermissions(0o000, of: locked)
            defer { try? TestFiles.setPermissions(0o700, of: locked) }
            let readable = try TestFiles.file("TCC.db", in: directory)

            let checker = LocalPermissionChecker(probes: [directory.appending(path: "missing"), locked, readable])

            #expect(await checker.hasFullDiskAccess())
        }
    }

    @Test func missingOrBlockedProbesMeanNoAccess() async throws {
        try await TestDirectory.with { directory in
            let locked = try TestFiles.file("TCC.db", in: directory)
            try TestFiles.setPermissions(0o000, of: locked)
            defer { try? TestFiles.setPermissions(0o600, of: locked) }

            #expect(
                !(await LocalPermissionChecker(probes: [locked, directory.appending(path: "x")]).hasFullDiskAccess()))
            #expect(!(await LocalPermissionChecker(probes: []).hasFullDiskAccess()))
        }
    }

    @Test func defaultProbesLieBelowTheGivenHome() {
        let home = URL(filePath: "/Users/tester", directoryHint: .isDirectory)

        let probes = LocalPermissionChecker.defaultProbes(userHome: home).map { $0.path(percentEncoded: false) }

        #expect(probes.contains("/Users/tester/Library/Safari/"))
        #expect(probes.contains("/Library/Application Support/com.apple.TCC/TCC.db"))
        #expect(probes.filter { !$0.hasPrefix("/Users/tester/") }.count == 1)
    }

    // MARK: Stage 2

    @Test(.tags(.system), .enabled(if: SystemTests.isEnabled))
    func realCheckAnswersWithoutChangingAnything() async {
        let checker = LocalPermissionChecker(userHome: FileManager.default.homeDirectoryForCurrentUser)
        let first = await checker.hasFullDiskAccess()
        #expect(await checker.hasFullDiskAccess() == first)
    }
}
