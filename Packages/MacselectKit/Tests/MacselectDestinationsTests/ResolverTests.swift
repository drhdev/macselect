import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDestinations

@Suite("Destination resolver state logic")
struct ResolverTests {
    private let shareURL = URL(string: "smb://nas.local/backup/mac") ?? URL(filePath: "/")

    // MARK: Local folder

    @Test func localFolderIsCreatedAndNeedsNoRelease() async throws {
        let fixture = ResolverFixture()
        let destination = Destination(kind: .localFolder(SourceRef(path: "~/Backups/macselect")))
        let session = try await fixture.resolver.prepareSession(destination)
        #expect(DestinationPath.normalizedPath(session.folder) == "/Users/tester/Backups/macselect")
        #expect(await fixture.fileSystem.itemExists(at: session.folder))
        await session.release()
        #expect(fixture.disks.snapshot.unmounted.isEmpty)
    }

    @Test func localFolderOnMissingVolumeIsNotConnected() async throws {
        let fixture = ResolverFixture()
        let destination = Destination(kind: .localFolder(SourceRef(path: "/Volumes/Archive/backups")))
        #expect(await fixture.resolver.availability(of: destination) == .notConnected)
        await #expect(throws: MacselectError.volumeNotFound(name: "Archive")) {
            _ = try await fixture.resolver.prepare(destination)
        }
        #expect(await fixture.fileSystem.allPaths(below: "/Volumes").isEmpty)
    }

    @Test func localFolderNotYetCreatedIsAvailable() async {
        let fixture = ResolverFixture()
        let destination = Destination(kind: .localFolder(SourceRef(path: "~/Backups/new")))
        #expect(
            await fixture.resolver.availability(of: destination) == .available(FakeVolumeInfoProvider.startupVolume))
    }

    // MARK: Removable drive

    @Test func mountedDriveStaysMounted() async throws {
        let fixture = ResolverFixture()
        await fixture.mountUSB()
        let destination = Destination(
            kind: .removableVolume(
                volumeUUID: ResolverFixture.usbUUID.lowercased(), subfolder: "macselect", ejectAfterRun: false))
        guard case .available(let volume) = await fixture.resolver.availability(of: destination) else {
            Issue.record("Expected the drive to be available")
            return
        }
        #expect(volume.name == "USB")
        let session = try await fixture.resolver.prepareSession(destination)
        #expect(DestinationPath.normalizedPath(session.folder) == "/Volumes/USB/macselect")
        await session.release()
        #expect(fixture.disks.snapshot.mounted.isEmpty)
        #expect(fixture.disks.snapshot.unmounted.isEmpty)
        #expect(fixture.disks.snapshot.ejected.isEmpty)
    }

    @Test func driveMountedByMacselectIsUnmountedOnce() async throws {
        let fixture = ResolverFixture()
        fixture.disks.attach(uuid: ResolverFixture.usbUUID, at: ResolverFixture.usbMountPoint)
        await fixture.fileSystem.addDirectory("/Volumes/USB")
        let destination = Destination(
            kind: .removableVolume(volumeUUID: ResolverFixture.usbUUID, subfolder: "", ejectAfterRun: false))
        #expect(await fixture.resolver.availability(of: destination) == .notConnected)
        let session = try await fixture.resolver.prepareSession(destination)
        #expect(fixture.disks.snapshot.mounted == [ResolverFixture.usbUUID])
        await session.release()
        await session.release()
        #expect(fixture.disks.snapshot.unmounted == [ResolverFixture.usbMountPoint])
    }

    @Test func ejectAfterRunEjectsEvenWhenAlreadyMounted() async throws {
        let fixture = ResolverFixture()
        await fixture.mountUSB()
        let destination = Destination(
            kind: .removableVolume(volumeUUID: ResolverFixture.usbUUID, subfolder: "", ejectAfterRun: true))
        let session = try await fixture.resolver.prepareSession(destination)
        await session.release()
        #expect(fixture.disks.snapshot.ejected == [ResolverFixture.usbMountPoint])
        #expect(fixture.disks.snapshot.unmounted.isEmpty)
    }

    @Test func missingDriveThrowsVolumeNotFound() async {
        let fixture = ResolverFixture()
        let destination = Destination(
            kind: .removableVolume(volumeUUID: ResolverFixture.usbUUID, subfolder: "", ejectAfterRun: false))
        await #expect(throws: MacselectError.volumeNotFound(name: "1A2B3C4D")) {
            _ = try await fixture.resolver.prepare(destination)
        }
        #expect(await fixture.resolver.displayName(of: destination) == "1A2B3C4D")
    }

    @Test func subfolderEscapingTheDriveIsRefusedBeforeMounting() async {
        let fixture = ResolverFixture()
        fixture.disks.attach(uuid: ResolverFixture.usbUUID, at: ResolverFixture.usbMountPoint)
        let destination = Destination(
            kind: .removableVolume(volumeUUID: ResolverFixture.usbUUID, subfolder: "../etc", ejectAfterRun: false))
        await #expect(throws: MacselectError.self) { _ = try await fixture.resolver.prepare(destination) }
        #expect(fixture.disks.snapshot.mounted.isEmpty)
    }

    // MARK: Network share

    @Test func alreadyMountedShareStaysMounted() async throws {
        let fixture = ResolverFixture()
        await fixture.mountShare()
        let destination = Destination(kind: .networkShare(url: shareURL, username: "tester"))
        let session = try await fixture.resolver.prepareSession(destination)
        #expect(DestinationPath.normalizedPath(session.folder) == "/Volumes/backup/mac")
        #expect(fixture.shares.requests.isEmpty)
        await session.release()
        #expect(fixture.shares.unmounted.isEmpty)
    }

    @Test func shareMountedByMacselectIsUnmountedAfterTheLastSession() async throws {
        let fixture = ResolverFixture(secrets: [.networkCredential(url: shareURL, username: "tester"): SecretData("pw")]
        )
        await fixture.allowShareMount()
        let destination = Destination(kind: .networkShare(url: shareURL, username: "tester"))
        let first = try await fixture.resolver.prepareSession(destination)
        #expect(
            fixture.shares.requests == [
                .init(url: URL(string: "smb://nas.local/backup") ?? shareURL, login: "user tester")
            ])
        // The second session finds the share in the mount table but must not take over its ownership.
        fixture.mountTable.set([
            MountEntry(
                mountPoint: ResolverFixture.shareMountPoint, source: "//tester@nas.local/backup",
                fileSystemType: "smbfs")
        ])
        let second = try await fixture.resolver.prepareSession(destination)
        await first.release()
        #expect(fixture.shares.unmounted.isEmpty)
        await second.release()
        #expect(fixture.shares.unmounted == [ResolverFixture.shareMountPoint])
    }

    @Test func missingPasswordMountsNothing() async {
        let fixture = ResolverFixture()
        await fixture.allowShareMount()
        let destination = Destination(kind: .networkShare(url: shareURL, username: "tester"))
        await #expect(throws: MacselectError.passwordMissing) { _ = try await fixture.resolver.prepare(destination) }
        #expect(fixture.shares.requests.isEmpty)
    }

    @Test func mountFailureIsPassedOn() async {
        let fixture = ResolverFixture()
        fixture.shares.fail(with: .passwordIncorrect)
        let destination = Destination(kind: .networkShare(url: shareURL, username: nil))
        await #expect(throws: MacselectError.passwordIncorrect) { _ = try await fixture.resolver.prepare(destination) }
        #expect(fixture.shares.requests.map(\.login) == ["guest"])
    }

    @Test func folderFailureUnmountsTheShareImmediately() async {
        let fixture = ResolverFixture()
        await fixture.allowShareMount()
        await fixture.fileSystem.failOperations(at: "/Volumes/backup/mac")
        let destination = Destination(kind: .networkShare(url: shareURL, username: nil))
        await #expect(throws: MacselectError.self) { _ = try await fixture.resolver.prepare(destination) }
        #expect(fixture.shares.unmounted == [ResolverFixture.shareMountPoint])
        #expect(await fixture.registry.users(of: ResolverFixture.shareMountPoint) == 0)
    }

    @Test func availabilityProbesUnmountedShares() async {
        let fixture = ResolverFixture()
        let destination = Destination(kind: .networkShare(url: shareURL, username: nil))
        #expect(await fixture.resolver.availability(of: destination) == .unreachable)
        fixture.probe.setReachable(true)
        guard case .available(let volume) = await fixture.resolver.availability(of: destination) else {
            Issue.record("Expected the share to be available")
            return
        }
        #expect(volume.isNetwork)
        #expect(volume.fileSystem == .smb)
        #expect(fixture.probe.probes == ["nas.local:445", "nas.local:445"])
        #expect(fixture.shares.requests.isEmpty)
    }

    @Test func mountedShareIsAvailableWithoutProbe() async {
        let fixture = ResolverFixture()
        await fixture.mountShare()
        let destination = Destination(kind: .networkShare(url: shareURL, username: nil))
        guard case .available(let volume) = await fixture.resolver.availability(of: destination) else {
            Issue.record("Expected the share to be available")
            return
        }
        #expect(volume.availableBytes == 64_000_000_000)
        #expect(fixture.probe.probes.isEmpty)
    }

    @Test func invalidShareIsUnreachable() async throws {
        let fixture = ResolverFixture()
        let destination = Destination(kind: .networkShare(url: try #require(URL(string: "afp://nas/x")), username: nil))
        #expect(await fixture.resolver.availability(of: destination) == .unreachable)
        #expect(await fixture.resolver.displayName(of: destination) == "afp://nas/x")
    }

    @Test func displayNameOfShare() async {
        let fixture = ResolverFixture()
        let destination = Destination(kind: .networkShare(url: shareURL, username: nil))
        #expect(await fixture.resolver.displayName(of: destination) == "nas.local/backup/mac")
    }

    // MARK: Registry

    @Test func registryKeepsFirstOwnership() async {
        let registry = MountRegistry()
        let point = URL(filePath: "/Volumes/x/", directoryHint: .isDirectory)
        await registry.checkIn(point, mountedByMacselect: true)
        await registry.checkIn(URL(filePath: "/Volumes/x"), mountedByMacselect: false)
        #expect(await registry.users(of: point) == 2)
        #expect(await registry.checkOut(point) == .stillInUse)
        #expect(await registry.checkOut(point) == .lastUserDone(mountedByMacselect: true))
        #expect(await registry.checkOut(point) == .lastUserDone(mountedByMacselect: false))
    }
}
