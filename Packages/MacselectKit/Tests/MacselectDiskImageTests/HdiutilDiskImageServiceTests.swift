import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDiskImage

@Suite("HdiutilDiskImageService (recording runner)")
struct HdiutilDiskImageServiceTests {
    static let password = SecretData("correct horse battery staple")
    static let image = URL(filePath: "/tmp/macselect-test/run.sparseimage")

    private func makeService(_ runner: some ProcessRunning, mountRoot: URL = URL(filePath: "/tmp/unused"))
        -> HdiutilDiskImageService
    {
        HdiutilDiskImageService(runner: runner, mountRoot: mountRoot)
    }

    // MARK: create

    @Test func createBuildsEncryptedSparseImage() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: "create", output: HdiutilFixtures.createOutput)
        let request = CreateImageRequest(
            url: Self.image, volumeName: "Passwords & Keys", sizeBytes: 10 * 1024 * 1024 + 1, format: .sparseImage)

        let created = try await makeService(runner).create(request, password: Self.password)

        let call = try #require(await runner.calls.first)
        #expect(call.executable == "/usr/bin/hdiutil")
        #expect(
            call.arguments == [
                "create", "-size", "10241k", "-fs", "APFS", "-type", "SPARSE", "-encryption", "AES-256",
                "-stdinpass", "-volname", "Passwords & Keys", "-plist", "/tmp/macselect-test/run.sparseimage",
            ])
        #expect(call.usedStandardInput)
        #expect(!call.lowPriority)
        #expect(created == URL(filePath: "/tmp/macselect-test/run.sparseimage"))
    }

    @Test func createSparseBundleWithLowPriority() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: "create", output: HdiutilFixtures.createOutput)
        let request = CreateImageRequest(
            url: URL(filePath: "/Volumes/NAS/Archive.sparsebundle"), volumeName: "Archive", sizeBytes: 2048,
            format: .sparseBundle, lowPriority: true)

        _ = try await makeService(runner).create(request, password: Self.password)

        let call = try #require(await runner.calls.first)
        #expect(call.arguments.contains("SPARSEBUNDLE"))
        #expect(call.arguments[call.arguments.firstIndex(of: "-size").map { $0 + 1 } ?? 0] == "2k")
        #expect(call.lowPriority)
    }

    static let sizeCases: [(Int64, String)] = [
        (0, "1k"), (1, "1k"), (1024, "1k"), (1025, "2k"), (5 * 1024 * 1024 * 1024, "5242880k"),
    ]

    @Test(arguments: sizeCases)
    func sizeIsRoundedUpToKibibytes(bytes: Int64, expected: String) {
        #expect(HdiutilArguments.sizeSpecifier(bytes: bytes) == expected)
    }

    @Test func createFallsBackToRequestedURLWhenOutputListIsEmpty() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: "create", output: #"<plist version="1.0"><array/></plist>"#)
        let request = CreateImageRequest(url: Self.image, volumeName: "x", sizeBytes: 1, format: .sparseImage)
        #expect(try await makeService(runner).create(request, password: Self.password) == Self.image)
    }

    // MARK: Passwords

    @Test func passwordNeverAppearsInArguments() async throws {
        try await TestDirectory.with { directory in
            let runner = RecordingProcessRunner()
            await runner.respond(toVerb: "create", output: HdiutilFixtures.createOutput)
            await runner.respond(toVerb: "attach", output: HdiutilFixtures.attachOutput)
            let service = makeService(runner, mountRoot: directory)
            let secret = SecretData("Sup3r-Secret!")
            _ = try await service.create(
                CreateImageRequest(url: Self.image, volumeName: "v", sizeBytes: 1, format: .sparseImage),
                password: secret)
            _ = try await service.convert(
                ConvertImageRequest(
                    source: Self.image, destination: directory.appending(path: "out.dmg"), format: .compressed),
                password: secret)
            try await service.changePassword(of: Self.image, from: secret, to: SecretData("N3w-Secret!"))
            try await service.compact(Self.image, password: secret)

            let calls = await runner.calls
            #expect(calls.map { $0.arguments.first } == ["create", "attach", "create", "detach", "chpass", "compact"])
            for call in calls {
                #expect(call.usedStandardInput == (call.arguments.first != "detach"))
                #expect(!call.arguments.contains { $0.contains("Secret") })
            }
        }
    }

    @Test func emptyPasswordIsRejectedBeforeAnyCall() async throws {
        let runner = RecordingProcessRunner()
        let service = makeService(runner)
        await #expect(throws: MacselectError.passwordMissing) {
            _ = try await service.attach(Self.image, password: SecretData(""))
        }
        await #expect(throws: MacselectError.passwordMissing) {
            try await service.changePassword(of: Self.image, from: Self.password, to: SecretData(""))
        }
        #expect(await runner.calls.isEmpty)
    }

    @Test func passphrasesAreNullTerminatedInHdiutilOrder() async throws {
        try await TestDirectory.with { directory in
            let runner = StandardInputCapturingRunner(outputs: [
                "attach": HdiutilFixtures.attachOutput, "create": HdiutilFixtures.convertOutput,
            ])
            let service = makeService(runner, mountRoot: directory)
            try await service.changePassword(of: Self.image, from: SecretData("old"), to: SecretData("new"))
            _ = try await service.convert(
                ConvertImageRequest(
                    source: Self.image, destination: directory.appending(path: "o.dmg"), format: .readOnly),
                password: SecretData("pw"))
            try await service.verify(Self.image, password: SecretData("check"))

            let inputs = await runner.inputs
            #expect(inputs.count == 5)
            #expect(inputs[0] == Array("old\0new\0".utf8))
            // convert: one passphrase to unlock the source, one for the new image, nothing for the detach.
            #expect(inputs[1] == Array("pw\0".utf8))
            #expect(inputs[2] == Array("pw\0".utf8))
            #expect(inputs[3] == nil)
            #expect(inputs[4] == Array("check\0".utf8))
        }
    }

    // MARK: attach / detach

    @Test func attachHidesVolumeAndParsesMountedImage() async throws {
        try await TestDirectory.with { directory in
            let mountRoot = directory.appending(path: "mounts", directoryHint: .isDirectory)
            let runner = RecordingProcessRunner()
            await runner.respond(toVerb: "attach", output: HdiutilFixtures.attachOutput)

            let mounted = try await makeService(runner, mountRoot: mountRoot).attach(
                Self.image, password: Self.password)

            let call = try #require(await runner.calls.first)
            #expect(
                call.arguments == [
                    "attach", "-nobrowse", "-mountrandom", mountRoot.path(percentEncoded: false), "-owners", "on",
                    "-stdinpass", "-plist", Self.image.path(percentEncoded: false),
                ])
            #expect(call.usedStandardInput)
            #expect(mounted.devicePath == "/dev/disk7")
            #expect(
                mounted.mountPoint
                    == URL(filePath: "/tmp/macselect-test/mounts/dmg.Ab12Cd", directoryHint: .isDirectory))
            #expect(mounted.imageURL == Self.image)
            let attributes = try FileManager.default.attributesOfItem(atPath: mountRoot.path(percentEncoded: false))
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        }
    }

    @Test func attachWithoutMountedVolumeFails() async throws {
        try await TestDirectory.with { directory in
            let runner = RecordingProcessRunner()
            await runner.respond(
                toVerb: "attach",
                output: #"<plist version="1.0"><dict><key>system-entities</key><array/></dict></plist>"#)
            let service = makeService(runner, mountRoot: directory)
            await #expect(
                throws: MacselectError.diskImageFailed(
                    operation: "attach", detail: "Unexpected output: no mounted volume.")
            ) {
                _ = try await service.attach(Self.image, password: Self.password)
            }
        }
    }

    @Test(arguments: [false, true])
    func detachUsesDeviceAndForceFlag(force: Bool) async throws {
        let runner = RecordingProcessRunner()
        let mounted = MountedImage(imageURL: Self.image, mountPoint: URL(filePath: "/tmp/m"), devicePath: "/dev/disk7")
        try await makeService(runner).detach(mounted, force: force)
        let call = try #require(await runner.calls.first)
        #expect(call.arguments == (force ? ["detach", "/dev/disk7", "-force"] : ["detach", "/dev/disk7"]))
        #expect(!call.usedStandardInput)
    }

    @Test func detachStillRunsForcedWhenCallerIsCancelled() async throws {
        let runner = RecordingProcessRunner()
        let service = makeService(runner)
        let mounted = MountedImage(imageURL: Self.image, mountPoint: URL(filePath: "/tmp/m"), devicePath: "/dev/disk7")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await service.detach(mounted, force: false)
        }
        try await task.value
        let call = try #require(await runner.calls.first)
        #expect(call.arguments == ["detach", "/dev/disk7", "-force"])
    }

    @Test func otherCallsAreCancelledWithTheCaller() async throws {
        let runner = RecordingProcessRunner()
        let service = makeService(runner)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await service.compact(Self.image, password: Self.password)
        }
        await #expect(throws: MacselectError.cancelled) { try await task.value }
        #expect(await runner.calls.isEmpty)
    }

    // MARK: convert / verify / chpass / compact / info

    @Test(arguments: [(FinalImageFormat.compressed, "ULFO"), (.readOnly, "UDRO")])
    func convertBuildsReadOnlyEncryptedImage(format: FinalImageFormat, expected: String) async throws {
        try await TestDirectory.with { directory in
            let runner = RecordingProcessRunner()
            await runner.respond(toVerb: "attach", output: HdiutilFixtures.attachOutput)
            await runner.respond(toVerb: "create", output: HdiutilFixtures.convertOutput)
            let destination = URL(filePath: "/tmp/macselect-test/Keys_2026-12-01.dmg")
            let request = ConvertImageRequest(
                source: Self.image, destination: destination, format: format, lowPriority: true)

            let converted = try await makeService(runner, mountRoot: directory).convert(
                request, password: Self.password)

            let calls = await runner.calls
            #expect(
                calls.map(\.arguments) == [
                    [
                        "attach", "-readonly", "-nobrowse", "-mountrandom", directory.path(percentEncoded: false),
                        "-owners", "on", "-stdinpass", "-plist", Self.image.path(percentEncoded: false),
                    ],
                    [
                        "create", "-srcfolder", "/tmp/macselect-test/mounts/dmg.Ab12Cd/", "-format", expected, "-fs",
                        "APFS", "-volname", "run", "-encryption", "AES-256", "-stdinpass", "-anyowners", "-noatomic",
                        "-plist", destination.path(percentEncoded: false),
                    ],
                    ["detach", "/dev/disk7"],
                ])
            #expect(calls.prefix(2).allSatisfy { $0.lowPriority })
            #expect(!calls.contains { $0.arguments.first == "convert" })
            #expect(converted == destination)
        }
    }

    @Test func convertDetachesTheSourceWhenCreatingFails() async throws {
        try await TestDirectory.with { directory in
            let runner = RecordingProcessRunner()
            await runner.respond(toVerb: "attach", output: HdiutilFixtures.attachOutput)
            await runner.respond(
                toVerb: "create", exitCode: 1, error: "hdiutil: create failed - No space left on device")
            let request = ConvertImageRequest(
                source: Self.image, destination: directory.appending(path: "o.dmg"), format: .compressed)

            await #expect(throws: MacselectError.self) {
                _ = try await makeService(runner, mountRoot: directory).convert(request, password: Self.password)
            }
            #expect(await runner.calls.last?.arguments == ["detach", "/dev/disk7"])
        }
    }

    @Test func convertForcesTheDetachWhenTheNormalDetachFails() async throws {
        try await TestDirectory.with { directory in
            let runner = RecordingProcessRunner()
            await runner.respond(toVerb: "attach", output: HdiutilFixtures.attachOutput)
            await runner.respond(toVerb: "create", output: HdiutilFixtures.convertOutput)
            await runner.respond(
                when: { $0 == ["detach", "/dev/disk7"] },
                with: ProcessResult(exitCode: 16, standardOutput: Data(), standardError: Data("Resource busy".utf8)))
            let request = ConvertImageRequest(
                source: Self.image, destination: directory.appending(path: "o.dmg"), format: .compressed)

            _ = try await makeService(runner, mountRoot: directory).convert(request, password: Self.password)

            #expect(
                await runner.calls.suffix(2).map(\.arguments) == [
                    ["detach", "/dev/disk7"], ["detach", "/dev/disk7", "-force"],
                ])
        }
    }

    @Test func verifyChpassCompactAndInfoArguments() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: "info", output: HdiutilFixtures.infoOutput)
        let service = makeService(runner)
        try await service.verify(Self.image, password: Self.password)
        try await service.changePassword(of: Self.image, from: Self.password, to: SecretData("other"))
        try await service.compact(Self.image, password: Self.password)
        _ = try await service.attachedImages()

        let path = Self.image.path(percentEncoded: false)
        #expect(
            await runner.calls.map(\.arguments) == [
                ["verify", "-stdinpass", path],
                ["chpass", "-oldstdinpass", "-newstdinpass", path],
                ["compact", path, "-stdinpass"],
                ["info", "-plist"],
            ])
        #expect(await runner.calls.last?.usedStandardInput == false)
    }

    @Test func attachedImagesListsOnlyMountedImages() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: "info", output: HdiutilFixtures.infoOutput)
        let images = try await makeService(runner).attachedImages()
        #expect(
            images == [
                MountedImage(
                    imageURL: URL(filePath: "/tmp/macselect-test/run.sparseimage"),
                    mountPoint: URL(filePath: "/tmp/macselect-test/mounts/dmg.Ab12Cd", directoryHint: .isDirectory),
                    devicePath: "/dev/disk7")
            ])
    }

    @Test func lowPriorityFollowsUtilityTaskPriority() {
        #expect(HdiutilDiskImageService.prefersLowPriority(.background))
        #expect(HdiutilDiskImageService.prefersLowPriority(.utility))
        #expect(!HdiutilDiskImageService.prefersLowPriority(.medium))
        #expect(!HdiutilDiskImageService.prefersLowPriority(.userInitiated))
    }
}
