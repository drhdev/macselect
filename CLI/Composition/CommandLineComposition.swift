import Foundation
import MacselectDestinations
import MacselectDiskImage
import MacselectEngine
import MacselectFileSystem
import MacselectKeychain
import MacselectModel
import MacselectPorts
import MacselectStore

/// Composition root of the command-line tool: wires the real adapters (CLAUDE.md §4). Shares no code with
/// `App/`; both read the same folders and keychain items, chosen by `AppPaths` and the bundle identifier.
enum CommandLineComposition {
    /// Environment variable that selects a stage-2 test keychain prefix. Accepted only with the test prefix
    /// `local.macselect.test.`, so it can never point the tool at the items of another build.
    static let keychainPrefixVariable = "MACSELECT_KEYCHAIN_PREFIX"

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
            prefix: keychainPrefix(environment: environment, isDevelopmentBuild: isDevelopmentBuild))
        let collections = FileCollectionStore(paths: paths, reader: reader, writer: writer)
        let history = FileHistoryStore(paths: paths, reader: reader, writer: writer)
        // One-shot process: no cache, so the run and the preview always see the current files (E24).
        let resolver = CollectionResolver(
            fileSystem: reader, permissions: LocalPermissionChecker(userHome: home), bookmarks: bookmarks,
            clock: clock, home: home, cacheLifetime: 0)
        let images = HdiutilDiskImageService(
            runner: SystemProcessRunner(),
            mountRoot: paths.temporaryRoot.appending(path: "Mounts", directoryHint: .isDirectory))
        let destinations = SystemDestinationResolver(
            files: DestinationFileServices(reader: reader, writer: writer, copier: copier, volumes: volumes),
            secrets: secrets, bookmarks: bookmarks, homeDirectory: home)

        let runner = RunExecutor(
            dependencies: RunDependencies(
                resolver: resolver, fileNames: FileNameRenderer(), retention: RetentionPlanner(),
                constraints: TargetConstraintChecker(), images: images, destinations: destinations,
                fileReader: reader, fileWriter: writer, fileCopier: copier, volumes: volumes, secrets: secrets,
                settings: FileSettingsStore(paths: paths, reader: reader, writer: writer), history: history,
                // The root helper client (C3) is not wired yet; root-only entries are skipped with a warning.
                privilegedFiles: nil, clock: clock, paths: paths,
                environment: RunEnvironment(hostName: hostName(), appVersion: version(of: bundle)),
                activity: ProcessRunActivity()))
        // Deliberately no `removeOrphanedTemporaryImages()`: the app may be running a backup right now, and
        // its temporary image lives in the same folder. Orphans are cleaned up when the app launches.
        return CLIServices(
            collections: collections, history: history, resolver: resolver, runner: runner, paths: paths)
    }

    /// The keychain prefix by bundle identifier (E18), or a test prefix from the environment.
    static func keychainPrefix(environment: [String: String], isDevelopmentBuild: Bool) -> KeychainServicePrefix {
        if let value = environment[keychainPrefixVariable], value.hasPrefix("local.macselect.test."),
            let prefix = KeychainServicePrefix(rawValue: value)
        {
            return prefix
        }
        return isDevelopmentBuild ? .development : .release
    }

    /// The version from the Info.plist section embedded in the binary.
    static func version(of bundle: Bundle) -> String {
        bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    /// The computer name for `{host}` and the manifest, the same value the app uses.
    private static func hostName() -> String {
        Host.current().localizedName ?? ProcessInfo.processInfo.hostName
    }
}
