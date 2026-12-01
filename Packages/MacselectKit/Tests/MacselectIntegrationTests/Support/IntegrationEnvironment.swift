import Foundation
import MacselectDestinations
import MacselectDiskImage
import MacselectFileSystem
import MacselectModel
import MacselectPorts
import MacselectStore
import MacselectTestSupport

@testable import MacselectEngine

/// A `RunExecutor` wired like `App/CompositionRoot.swift`, but with every path inside one
/// `$TMPDIR/macselect-test-<UUID>` folder: app data (like `MACSELECT_HOME`), temporary images, mount points,
/// sources and destinations. Secrets come from an in-memory store; the keychain has its own stage-2 suite.
///
/// Stage 2 only. Every image is recorded in the ledger before it is created or attached
/// (`LedgeredDiskImageService`), and `with(_:)` force-detaches whatever is still attached from the folder.
struct IntegrationEnvironment {
    let directory: URL
    let paths: AppPaths
    let password = SecretData("macselect-test-\(UUID().uuidString)")
    let images: LedgeredDiskImageService
    let reader = LocalFileSystemReader()
    let writer = LocalFileWriter()
    let copier = LocalFileCopier()
    let history: FileHistoryStore
    let executor: RunExecutor

    /// Volume and collection names start with `macselect-test-` so every sweep of `cleanup.sh` finds them.
    let collectionName = "macselect-test-\(UUID().uuidString.prefix(8))"

    private init(directory: URL) {
        self.directory = directory
        paths = AppPaths(
            root: directory.appending(path: "AppData", directoryHint: .isDirectory),
            userHome: directory.appending(path: "Home", directoryHint: .isDirectory),
            temporaryRoot: directory.appending(path: "Temp", directoryHint: .isDirectory))
        images = LedgeredDiskImageService(
            base: HdiutilDiskImageService(
                runner: SystemProcessRunner(),
                mountRoot: directory.appending(path: "Mounts", directoryHint: .isDirectory)),
            testFolder: directory)
        let volumes = LocalVolumeInfoProvider()
        let bookmarks = LocalBookmarkResolver()
        let clock = SystemWallClock()
        let secrets = InMemorySecretStore(secrets: [.imagePassword(.default, version: 0): password])
        history = FileHistoryStore(paths: paths, reader: reader, writer: writer)
        let resolver = CollectionResolver(
            // The probe lies in the test folder, so no protected location of the user is read.
            fileSystem: reader, permissions: LocalPermissionChecker(probes: [directory]), bookmarks: bookmarks,
            clock: clock, home: paths.userHome, cacheLifetime: 0)
        let destinations = SystemDestinationResolver(
            files: DestinationFileServices(reader: reader, writer: writer, copier: copier, volumes: volumes),
            secrets: secrets, bookmarks: bookmarks, homeDirectory: paths.userHome)
        executor = RunExecutor(
            dependencies: RunDependencies(
                resolver: resolver, fileNames: FileNameRenderer(), retention: RetentionPlanner(),
                constraints: TargetConstraintChecker(), images: images, destinations: destinations,
                fileReader: reader, fileWriter: writer, fileCopier: copier, volumes: volumes, secrets: secrets,
                settings: FileSettingsStore(paths: paths, reader: reader, writer: writer), history: history,
                privilegedFiles: nil, clock: clock, paths: paths,
                environment: RunEnvironment(hostName: "macselect-test-host", appVersion: "0.0-test"),
                activity: NoRunActivity()))
    }

    /// Creates the environment in a fresh test folder, runs `body`, then force-detaches every image still
    /// attached from the folder and removes the folder, also when `body` throws.
    static func with(_ body: (IntegrationEnvironment) async throws -> Void) async throws {
        try await TestDirectory.with { directory in
            try TestLedger.record(kind: .directory, identifier: directory.lastPathComponent, path: directory)
            let environment = IntegrationEnvironment(directory: directory)
            var thrown: (any Error)?
            do {
                try await body(environment)
            } catch {
                thrown = error
            }
            await environment.detachEverything()
            if let thrown { throw thrown }
        }
    }

    // MARK: Fixtures

    /// Writes the files below `Sources/<name>` and returns that folder.
    func makeSource(_ name: String = "Documents", files: [String: Data]) throws -> URL {
        let folder = directory.appending(path: "Sources/\(name)", directoryHint: .isDirectory)
        for (relativePath, data) in files {
            let url = folder.appending(path: relativePath)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
        return folder
    }

    /// An empty destination folder below `Destinations/<name>`.
    func makeDestination(_ name: String = "Local") throws -> URL {
        let folder = directory.appending(path: "Destinations/\(name)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A collection that backs up `source` into the local folder `destination`, with full verification.
    func collection(source: URL, destination: URL, mode: Action.Mode = .newImageEachRun) -> BackupCollection {
        BackupCollection(
            name: collectionName,
            tree: [.item(ItemNode(source: SourceRef(path: source.path(percentEncoded: false))))],
            action: Action(
                mode: mode, fileNameTemplate: "{collection}_{counter}.dmg", verification: .full, password: .default),
            destinations: [
                Destination(
                    kind: .localFolder(SourceRef(path: destination.path(percentEncoded: false))), retention: .keepAll)
            ])
    }

    // MARK: Running

    /// Runs the collection and returns every snapshot; the last one carries the outcome.
    func run(_ collection: BackupCollection) async -> [RunProgress] {
        var snapshots: [RunProgress] = []
        for await snapshot in executor.run(RunRequest(collection: collection, trigger: .manual)) {
            snapshots.append(snapshot)
        }
        return snapshots
    }

    // MARK: Inspecting

    /// Attaches `image`, returns its manifest and the SHA-256 of every file the manifest lists (streamed from
    /// the image), and detaches it again in every case.
    func contents(of image: URL) async throws -> (manifest: Manifest, checksums: [String: String]) {
        let mounted = try await images.attach(image, password: password)
        var result: Result<(Manifest, [String: String]), any Error>
        do {
            let data = try Data(contentsOf: ImageLayout.manifestURL(in: mounted.mountPoint))
            let manifest = try ManifestCoding.decode(data)
            var checksums: [String: String] = [:]
            for entry in manifest.entries {
                let url = try ImageLayout.url(for: entry.targetPath, in: mounted.mountPoint)
                checksums[entry.targetPath] = try await copier.sha256(of: url)
            }
            result = .success((manifest, checksums))
        } catch {
            result = .failure(error)
        }
        try await images.detach(mounted, force: false)
        let (manifest, checksums) = try result.get()
        return (manifest, checksums)
    }

    /// Images attached from this environment's folder.
    func attachedTestImages() async throws -> [MountedImage] {
        try await images.attachedImages().filter { Self.isInside($0.imageURL, folder: directory) }
    }

    /// Relative paths of every item below `folder`, hidden ones included.
    func items(in folder: URL) throws -> [String] {
        let root = Self.canonicalPath(folder)
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else {
            return []
        }
        return enumerator.compactMap { item in
            guard let url = item as? URL else { return nil }
            return String(Self.canonicalPath(url).dropFirst(root.count))
        }
    }

    /// Safety net after each test: nothing from the test folder stays attached.
    private func detachEverything() async {
        guard let attached = try? await attachedTestImages() else { return }
        for image in attached {
            try? await images.detach(image, force: true)
        }
    }

    // MARK: Paths

    static func isInside(_ url: URL, folder: URL) -> Bool {
        canonicalPath(url).hasPrefix(canonicalPath(folder))
    }

    /// Without `/private` and with exactly one trailing slash for folders, so prefixes compare reliably.
    static func canonicalPath(_ url: URL) -> String {
        var path = url.standardizedFileURL.path(percentEncoded: false)
        if path.hasPrefix("/private/") { path.removeFirst("/private".count) }
        if url.hasDirectoryPath, !path.hasSuffix("/") { path += "/" }
        return path
    }
}
