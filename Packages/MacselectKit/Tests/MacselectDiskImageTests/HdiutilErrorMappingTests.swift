import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectDiskImage

@Suite("hdiutil error mapping")
struct HdiutilErrorMappingTests {
    static let image = URL(filePath: "/tmp/macselect-test/Keys.dmg")

    private func failing(_ verb: String, message: String, exitCode: Int32 = 1) async -> RecordingProcessRunner {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: verb, exitCode: exitCode, error: message)
        return runner
    }

    @Test func authenticationErrorMeansWrongPassword() async throws {
        let runner = await failing("attach", message: "hdiutil: attach failed - Authentication error")
        try await TestDirectory.with { directory in
            let service = HdiutilDiskImageService(runner: runner, mountRoot: directory)
            await #expect(throws: MacselectError.passwordIncorrect) {
                _ = try await service.attach(Self.image, password: SecretData("wrong"))
            }
        }
    }

    @Test func verifyFailureNamesTheFile() async throws {
        let runner = await failing("verify", message: "hdiutil: verify failed - checksum of image is invalid")
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        await #expect(throws: MacselectError.verificationFailed(fileName: "Keys.dmg")) {
            try await service.verify(Self.image, password: SecretData("pw"))
        }
    }

    @Test func missingImageIsReportedAsMissingSource() async throws {
        let runner = await failing("compact", message: "hdiutil: compact failed - No such file or directory")
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        await #expect(throws: MacselectError.sourceMissing(path: "/tmp/macselect-test/Keys.dmg")) {
            try await service.compact(Self.image, password: SecretData("pw"))
        }
    }

    @Test func existingDestinationIsAWriteFailure() async throws {
        try await TestDirectory.with { directory in
            let runner = await failing("create", message: "hdiutil: create failed - File exists")
            await runner.respond(toVerb: "attach", output: HdiutilFixtures.attachOutput)
            let service = HdiutilDiskImageService(runner: runner, mountRoot: directory)
            let request = ConvertImageRequest(
                source: URL(filePath: "/tmp/a.sparseimage"), destination: Self.image, format: .compressed)
            await #expect(
                throws: MacselectError.writeFailed(
                    path: "/tmp/macselect-test/Keys.dmg", detail: "hdiutil: create failed - File exists (exit code 1)")
            ) {
                _ = try await service.convert(request, password: SecretData("pw"))
            }
        }
    }

    @Test func deprecationNoticesAreNotPartOfTheDetail() {
        let result = ProcessResult(
            exitCode: 1, standardOutput: Data(),
            standardError: Data(
                """
                hdiutil: convert -format is deprecated. Use diskutil image create from instead.
                hdiutil: convert failed - Authentication error
                """.utf8))
        #expect(
            HdiutilErrorMapping.detailText(result) == "hdiutil: convert failed - Authentication error (exit code 1)")
    }

    @Test func deprecationNoticeOnStandardErrorDoesNotFailASuccessfulCall() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(
            toVerb: "info", output: HdiutilFixtures.infoOutput,
            error: "WARNING: hdiutil is deprecated. Use diskutil image instead.")
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        #expect(try await service.attachedImages().count == 1)
    }

    @Test func textBeforeThePropertyListIsIgnored() throws {
        let data = Data(("hdiutil: verb is deprecated\n" + HdiutilFixtures.createOutput).utf8)
        #expect(
            try HdiutilPropertyList.createdPaths(data, operation: "create")
                == [URL(filePath: "/tmp/macselect-test/run.sparseimage")])
    }

    @Test func otherFailuresKeepTheDetail() async throws {
        let runner = await failing(
            "detach", message: "hdiutil: couldn't unmount \"disk7\" - Resource busy", exitCode: 16)
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        let mounted = MountedImage(imageURL: Self.image, mountPoint: URL(filePath: "/tmp/m"), devicePath: "/dev/disk7")
        await #expect(
            throws: MacselectError.diskImageFailed(
                operation: "detach", detail: "hdiutil: couldn't unmount \"disk7\" - Resource busy (exit code 16)")
        ) {
            try await service.detach(mounted, force: false)
        }
    }

    @Test func unreadableOutputIsReported() async throws {
        let runner = RecordingProcessRunner()
        await runner.respond(toVerb: "info", output: "not a plist")
        let service = HdiutilDiskImageService(runner: runner, mountRoot: URL(filePath: "/tmp/unused"))
        await #expect(
            throws: MacselectError.diskImageFailed(operation: "info", detail: "Unreadable property list output.")
        ) {
            _ = try await service.attachedImages()
        }
    }

    @Test func detailFallsBackToOutputAndExitCode() {
        let empty = ProcessResult(exitCode: 5, standardOutput: Data(), standardError: Data())
        #expect(HdiutilErrorMapping.detailText(empty) == "exit code 5")
        let outputOnly = ProcessResult(exitCode: 1, standardOutput: Data(" failed \n".utf8), standardError: Data())
        #expect(HdiutilErrorMapping.detailText(outputOnly) == "failed (exit code 1)")
        let long = ProcessResult(
            exitCode: 1, standardOutput: Data(), standardError: Data(String(repeating: "x", count: 900).utf8))
        #expect(HdiutilErrorMapping.detailText(long).count < 600)
    }

    @Test func wholeDiskDetection() {
        #expect(HdiutilPropertyList.isWholeDisk("/dev/disk7"))
        #expect(HdiutilPropertyList.isWholeDisk("/dev/disk12"))
        #expect(!HdiutilPropertyList.isWholeDisk("/dev/disk7s1"))
        #expect(!HdiutilPropertyList.isWholeDisk("/dev/disk"))
        #expect(!HdiutilPropertyList.isWholeDisk("/dev/rdisk7"))
    }
}
