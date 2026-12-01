import CryptoKit
import Foundation
import MacselectDestinations
import MacselectDiskImage
import MacselectEngine
import MacselectFileSystem
import MacselectHelperProtocol
import MacselectKeychain
import MacselectModel
import MacselectPorts
import MacselectStore
import SystemConfiguration

/// Composition root of the command-line tool: wires the real adapters (CLAUDE.md §4). Shares no code with
/// `App/`; both read the same folders and keychain items, chosen by `AppPaths` and the bundle identifier.
enum CommandLineComposition {
    /// Folder name prefix of isolated test homes (`macselect-test-<UUID>`, CLAUDE.md §7).
    static let testFolderPrefix = "macselect-test-"

    /// Builds the services for this process.
    static func makeServices(
        environment: [String: String] = ProcessInfo.processInfo.environment, bundle: Bundle = .main
    ) -> CLIServices {
        let isDevelopmentBuild = bundle.bundleIdentifier?.hasSuffix(".dev") ?? false
        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser
        let applicationSupport =
            fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? home.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        let paths = AppPaths.resolve(
            environment: environment, applicationSupport: applicationSupport, userHome: home,
            temporaryDirectory: fileManager.temporaryDirectory, isDevelopmentBuild: isDevelopmentBuild)

        let reader = LocalFileSystemReader()
        let writer = LocalFileWriter()
        let copier = LocalFileCopier()
        let volumes = LocalVolumeInfoProvider()
        let bookmarks = LocalBookmarkResolver()
        let clock = SystemWallClock()
        let secrets = KeychainSecretStore(
            prefix: keychainPrefix(environment: environment, root: paths.root, isDevelopmentBuild: isDevelopmentBuild))
        let collections = FileCollectionStore(paths: paths, reader: reader, writer: writer)
        let history = FileHistoryStore(paths: paths, reader: reader, writer: writer)
        let settings = FileSettingsStore(paths: paths, reader: reader, writer: writer)
        // One-shot process: no cache, so the run and the preview always see the current files (E24).
        // Rules without their own maximum age use the default from the settings, read once; unreadable means none.
        let defaultMaxAge = CachedDefaultMaxAge(settings: settings)
        let resolver = CollectionResolver(
            fileSystem: reader, permissions: LocalPermissionChecker(userHome: home), bookmarks: bookmarks,
            clock: clock, home: home, cacheLifetime: 0,
            defaultMaxAgeDays: { await defaultMaxAge.value() })
        let images = HdiutilDiskImageService(
            runner: SystemProcessRunner(),
            mountRoot: paths.temporaryRoot.appending(path: "Mounts", directoryHint: .isDirectory))
        let destinations = SystemDestinationResolver(
            files: DestinationFileServices(reader: reader, writer: writer, copier: copier, volumes: volumes),
            secrets: secrets, bookmarks: bookmarks, homeDirectory: home)

        let executor = RunExecutor(
            dependencies: RunDependencies(
                resolver: resolver, fileNames: FileNameRenderer(), retention: RetentionPlanner(),
                constraints: TargetConstraintChecker(), images: images, destinations: destinations,
                fileReader: reader, fileWriter: writer, fileCopier: copier, volumes: volumes, secrets: secrets,
                settings: settings, history: history,
                // Without an installed helper, root-only entries are skipped with a warning.
                privilegedFiles: XPCPrivilegedFileReader(
                    configuration: .forBundleIdentifier(bundle.bundleIdentifier), processRunner: SystemProcessRunner()),
                clock: clock, paths: paths,
                environment: RunEnvironment(hostName: hostName(), appVersion: version(of: bundle)),
                activity: ProcessRunActivity()))
        // Shared with the app, so the two never back up the same collection at once.
        let runner = LockingRunExecutor(base: executor, lock: CollectionRunLock(temporaryRoot: paths.temporaryRoot))
        // Deliberately no `removeOrphanedTemporaryImages()`: the app may be running a backup right now, and
        // its temporary image lives in the same folder. Orphans are cleaned up when the app launches.
        return CLIServices(
            collections: collections, history: history, resolver: resolver, runner: runner, paths: paths)
    }

    /// The keychain prefix, derived exactly like the app does (E18): a test prefix whenever `MACSELECT_HOME`
    /// redirects the data, otherwise by bundle identifier.
    static func keychainPrefix(environment: [String: String], root: URL, isDevelopmentBuild: Bool)
        -> KeychainServicePrefix
    {
        if let override = environment[AppPaths.homeOverrideVariable], !override.isEmpty {
            return .test(testIdentifier(for: root))
        }
        return isDevelopmentBuild ? .development : .release
    }

    /// The UUID of a test home: taken from a `macselect-test-<UUID>` folder name, otherwise derived from the
    /// path, so the tool and the app map the same test folder to the same keychain prefix.
    static func testIdentifier(for root: URL) -> UUID {
        let name = root.lastPathComponent
        if name.hasPrefix(testFolderPrefix), let uuid = UUID(uuidString: String(name.dropFirst(testFolderPrefix.count)))
        {
            return uuid
        }
        var bytes = Array(SHA256.hash(data: Data(root.standardizedFileURL.path(percentEncoded: false).utf8)).prefix(16))
        // RFC 9562 layout: version 8 (custom), variant 10.
        bytes[6] = (bytes[6] & 0x0F) | 0x80
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(
            uuid: (
                bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9],
                bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
            ))
    }

    /// The version from the Info.plist section embedded in the binary.
    static func version(of bundle: Bundle) -> String {
        bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    /// The computer name for `{host}` and the manifest, the same value the app uses.
    private static func hostName() -> String {
        (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? ProcessInfo.processInfo.hostName
    }
}
