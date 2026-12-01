import Darwin
import Testing

@testable import MacselectHelperProtocol

@Suite("MountedImagePolicy")
struct MountedImagePolicyTests {
    private static let caller: uid_t = 501
    private static let mountPoint = "/private/var/folders/ab/xyz/T/macselect-dev/Mounts/dmg.Q1w2E3"

    /// What macselect's own `hdiutil attach -nobrowse -mountrandom` mount looks like.
    private static let valid = MountFacts(
        openedPath: mountPoint, mountedOnName: mountPoint, mountedFromName: "/dev/disk7s1", fileSystemType: "apfs",
        ownerUID: caller, flags: UInt32(MNT_LOCAL | MNT_DONTBROWSE | MNT_NOSUID | MNT_NODEV),
        imagePath: "/private/var/folders/ab/xyz/T/macselect-dev/Images/run/1234.sparseimage",
        mountRoot: FileOwnership(ownerUID: caller, permissions: 0o700, kind: .directory))

    @Test func acceptsAMacselectMount() throws {
        try MountedImagePolicy.check(Self.valid, callerUID: Self.caller)
        var bundle = Self.valid
        bundle.imagePath = "/Volumes/NAS/backup/Dotfiles.sparsebundle"
        try MountedImagePolicy.check(bundle, callerUID: Self.caller)
    }

    @Test(arguments: Violation.allCases)
    func rejectsEachViolation(_ violation: Violation) {
        let (facts, caller) = violation.apply(to: Self.valid, caller: Self.caller)
        #expect(throws: HelperFailure.self) { try MountedImagePolicy.check(facts, callerUID: caller) }
    }

    @Test(arguments: [
        ("/a/b.sparseimage", true), ("/a/b.sparsebundle/", true), ("/a/b.dmg", false), ("/a/b", false),
        ("/a.sparseimage/b", false), ("relative.sparseimage", false),
    ])
    func recognizesImageFiles(_ path: String, _ expected: Bool) {
        #expect(MountedImagePolicy.isMacselectImageFile(path) == expected)
    }

    enum Violation: CaseIterable, Sendable {
        case callerIsRoot, notMountRoot, belowVolumes, notADisk, wrongFileSystem, rootFileSystem, notLocal
        case readOnly, browsable, otherOwner, noImage, dmgImage, foreignMountRoot, openMountRoot, missingMountRoot

        func apply(to valid: MountFacts, caller: uid_t) -> (MountFacts, uid_t) {
            var facts = valid
            var caller = caller
            switch self {
            case .callerIsRoot:
                caller = 0
                facts.ownerUID = 0
            case .notMountRoot: facts.openedPath = valid.mountedOnName + "/inner"
            case .belowVolumes:
                facts.openedPath = "/Volumes/Backup"
                facts.mountedOnName = "/Volumes/Backup"
            case .notADisk: facts.mountedFromName = "//user@nas/share"
            case .wrongFileSystem: facts.fileSystemType = "smbfs"
            case .rootFileSystem: facts.flags |= UInt32(MNT_ROOTFS)
            case .notLocal: facts.flags &= ~UInt32(MNT_LOCAL)
            case .readOnly: facts.flags |= UInt32(MNT_RDONLY)
            case .browsable: facts.flags &= ~UInt32(MNT_DONTBROWSE)
            case .otherOwner: facts.ownerUID = 502
            case .noImage: facts.imagePath = nil
            case .dmgImage: facts.imagePath = "/Users/x/Downloads/Installer.dmg"
            case .foreignMountRoot: facts.mountRoot = FileOwnership(ownerUID: 0, permissions: 0o755, kind: .directory)
            case .openMountRoot:
                facts.mountRoot = FileOwnership(ownerUID: caller, permissions: 0o777, kind: .directory)
            case .missingMountRoot: facts.mountRoot = nil
            }
            return (facts, caller)
        }
    }
}
