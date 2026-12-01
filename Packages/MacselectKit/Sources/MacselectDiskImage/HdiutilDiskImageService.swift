import Foundation
import MacselectModel
import MacselectPorts

/// Encrypted disk images through `/usr/bin/hdiutil`: AES-256, APFS, passphrases only via stdin.
///
/// Every call goes through a `ProcessRunning`, so the argument lists can be tested with a recording runner.
/// Calls not marked low priority still run at background priority when the calling task runs at `.utility`
/// or lower (scheduled runs, CLAUDE.md 3a).
public struct HdiutilDiskImageService: DiskImageServicing {
    /// The only executable this service starts.
    public static let executable = URL(filePath: "/usr/bin/hdiutil")

    private let runner: any ProcessRunning
    private let mountRoot: URL

    /// - Parameters:
    ///   - runner: starts `hdiutil`; `SystemProcessRunner` in the app.
    ///   - mountRoot: folder below which images are mounted with `-mountrandom`, e.g. a folder below
    ///     `AppPaths.temporaryRoot`. Created with permissions `0700` on the first attach if missing.
    public init(runner: any ProcessRunning, mountRoot: URL) {
        self.runner = runner
        self.mountRoot = mountRoot
    }

    // MARK: DiskImageServicing

    /// Creates an empty encrypted APFS image of type `SPARSE` or `SPARSEBUNDLE`.
    /// - Returns: the path hdiutil created (it may append `.sparseimage` or `.sparsebundle`).
    public func create(_ request: CreateImageRequest, password: SecretData) async throws(MacselectError) -> URL {
        let input = try PassphraseInput.make([password])
        let result = try await run(
            HdiutilArguments.create(request), input: input, operation: .create, image: request.url,
            lowPriority: request.lowPriority)
        return try HdiutilPropertyList.createdPaths(result.standardOutput, operation: "create").first ?? request.url
    }

    /// Attaches the image hidden from the Finder (`-nobrowse`) at a random mount point below `mountRoot`.
    public func attach(_ image: URL, password: SecretData) async throws(MacselectError) -> MountedImage {
        let input = try PassphraseInput.make([password])
        try prepareMountRoot()
        let result = try await run(
            HdiutilArguments.attach(image, mountRoot: mountRoot), input: input, operation: .attach, image: image)
        let mounted = try HdiutilPropertyList.mountedImage(result.standardOutput, image: image)
        DiskImageLog.hdiutil.info(
            "Attached \(mounted.devicePath, privacy: .public) at \(mounted.mountPoint.path(percentEncoded: false), privacy: .private)"
        )
        return mounted
    }

    /// Detaches the image. When the calling task is cancelled, the detach still runs, always with `-force`,
    /// so a cancelled run never leaves an image attached.
    public func detach(_ mounted: MountedImage, force: Bool) async throws(MacselectError) {
        let forced = force || Task.isCancelled
        let arguments = HdiutilArguments.detach(devicePath: mounted.devicePath, force: forced)
        let request = ProcessRequest(
            executable: Self.executable, arguments: arguments, lowPriority: Self.prefersLowPriority())
        let runner = runner
        // An unstructured task does not inherit the cancellation of the caller.
        let outcome = await Task {
            do throws(MacselectError) {
                return Result<ProcessResult, MacselectError>.success(try await runner.run(request))
            } catch {
                return .failure(error)
            }
        }.value
        let result = try outcome.get()
        guard result.exitCode == 0 else {
            throw HdiutilErrorMapping.error(for: result, operation: .detach, image: mounted.imageURL)
        }
        DiskImageLog.hdiutil.info(
            "Detached \(mounted.devicePath, privacy: .public) (force: \(forced, privacy: .public))")
    }

    /// Converts into a read-only, AES-256 encrypted image: `ULFO` (LZFSE) or `UDRO` (no compression).
    ///
    /// The passphrase is written twice: once to open the source, once for the new image.
    /// - Returns: the path hdiutil created (it may append `.dmg`).
    public func convert(_ request: ConvertImageRequest, password: SecretData) async throws(MacselectError) -> URL {
        let input = try PassphraseInput.make([password, password])
        let result = try await run(
            HdiutilArguments.convert(request), input: input, operation: .convert, image: request.destination,
            lowPriority: request.lowPriority)
        return try HdiutilPropertyList.createdPaths(result.standardOutput, operation: "convert").first
            ?? request.destination
    }

    /// Verifies the internal checksum of a read-only image without a passphrase.
    ///
    /// An empty passphrase is sent via stdin so hdiutil never shows a password prompt; encrypted images
    /// therefore fail with `.passwordIncorrect`. Use `verify(_:password:)` for encrypted images.
    public func verify(_ image: URL) async throws(MacselectError) {
        _ = try await run(
            HdiutilArguments.verify(image), input: SecretData(bytes: [0]), operation: .verify, image: image)
    }

    /// Verifies the internal checksum of an encrypted read-only image.
    /// - Throws: `.verificationFailed` if the checksum does not match, `.passwordIncorrect` for a wrong passphrase.
    public func verify(_ image: URL, password: SecretData) async throws(MacselectError) {
        let input = try PassphraseInput.make([password])
        _ = try await run(HdiutilArguments.verify(image), input: input, operation: .verify, image: image)
    }

    /// Changes the passphrase; old and new are written to stdin in this order.
    public func changePassword(of image: URL, from old: SecretData, to new: SecretData) async throws(MacselectError) {
        let input = try PassphraseInput.make([old, new])
        _ = try await run(HdiutilArguments.changePassword(image), input: input, operation: .chpass, image: image)
    }

    /// Gives back unused space of a sparse image or bundle. hdiutil refuses this on battery power.
    public func compact(_ image: URL, password: SecretData) async throws(MacselectError) {
        let input = try PassphraseInput.make([password])
        _ = try await run(HdiutilArguments.compact(image), input: input, operation: .compact, image: image)
    }

    /// All currently attached images that have a mounted volume (`hdiutil info -plist`).
    public func attachedImages() async throws(MacselectError) -> [MountedImage] {
        let result = try await run(HdiutilArguments.info(), input: nil, operation: .info, image: nil)
        return try HdiutilPropertyList.attachedImages(result.standardOutput)
    }

    // MARK: Helpers

    private func run(
        _ arguments: [String], input: SecretData?, operation: HdiutilErrorMapping.Operation, image: URL?,
        lowPriority: Bool = false
    ) async throws(MacselectError) -> ProcessResult {
        let request = ProcessRequest(
            executable: Self.executable, arguments: arguments, standardInput: input,
            lowPriority: lowPriority || Self.prefersLowPriority())
        let result = try await runner.run(request)
        guard result.exitCode == 0 else {
            let error = HdiutilErrorMapping.error(for: result, operation: operation, image: image)
            DiskImageLog.hdiutil.error(
                "hdiutil \(operation.rawValue, privacy: .public) failed: \(HdiutilErrorMapping.detailText(result), privacy: .private)"
            )
            throw error
        }
        return result
    }

    /// Scheduled runs call at `.utility` or lower; their hdiutil processes then run at background priority.
    static func prefersLowPriority(_ priority: TaskPriority = Task.currentPriority) -> Bool {
        priority <= .utility
    }

    private func prepareMountRoot() throws(MacselectError) {
        do {
            try FileManager.default.createDirectory(
                at: mountRoot, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            throw .writeFailed(path: mountRoot.path(percentEncoded: false), detail: error.localizedDescription)
        }
    }
}
