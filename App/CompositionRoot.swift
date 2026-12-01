import Foundation
import MacselectDestinations
import MacselectDiskImage
import MacselectEngine
import MacselectFileSystem
import MacselectHelperProtocol
import MacselectKeychain
import MacselectPorts
import MacselectStore
import MacselectTriggers
import MacselectUI

/// The app's object graph: real adapters behind the ports, plus the pieces the lifecycle needs directly.
struct AppComposition {
    let environment: AppEnvironment
    let services: ServiceContainer
    /// The real executor, for the launch cleanup of orphaned images.
    let executor: RunExecutor
    /// The executor every caller uses (window, menu bar, triggers).
    let runner: ObservedRunExecutor
    let triggers: any TriggerCoordinating
    /// Lets the launch cleanup leave alone the temporary image of a run the command-line tool is making.
    let runLock: CollectionRunLock
    /// The resolvers' default maximum age; the app delegate connects it to the app model.
    let defaultMaxAge: DefaultMaxAgeSource
}

/// Wires the real adapters into the service container (CLAUDE.md §4: adapters only here). Building the graph
/// touches nothing on disk and starts no observation; that happens in `AppLifecycle`.
enum CompositionRoot {
    static func makeComposition(environment: AppEnvironment = .current()) -> AppComposition {
        let paths = environment.paths
        let clock = SystemWallClock()

        // MARK: Files
        let reader = LocalFileSystemReader()
        let writer = LocalFileWriter()
        let copier = LocalFileCopier()
        let volumes = LocalVolumeInfoProvider()
        let bookmarks = LocalBookmarkResolver()
        let permissions = LocalPermissionChecker(userHome: paths.userHome)
        let diskImages = HdiutilDiskImageService(runner: SystemProcessRunner(), mountRoot: environment.mountRoot)

        // MARK: Storage and secrets
        let collections = FileCollectionStore(paths: paths, reader: reader, writer: writer)
        let settings = FileSettingsStore(paths: paths, reader: reader, writer: writer)
        let history = FileHistoryStore(paths: paths, reader: reader, writer: writer)
        let secrets = KeychainSecretStore(prefix: environment.keychainPrefix)

        // MARK: Destinations and observation
        let destinations = SystemDestinationResolver(
            files: DestinationFileServices(reader: reader, writer: writer, copier: copier, volumes: volumes),
            secrets: secrets, bookmarks: bookmarks, homeDirectory: paths.userHome)
        let volumeEvents = DiskArbitrationVolumeObserver(volumes: volumes)

        // MARK: Facades
        // Freshness warning for rules without their own maximum age (concept §4.4). Taken from the settings in
        // memory on every resolution, so a change in Settings shows up in the next preview.
        let defaultMaxAge = DefaultMaxAgeSource(settings: settings)
        let defaultMaxAgeDays: @Sendable () async -> Int? = { await defaultMaxAge.value() }
        let previewResolver = CollectionResolver(
            fileSystem: reader, permissions: permissions, bookmarks: bookmarks, clock: clock, home: paths.userHome,
            defaultMaxAgeDays: defaultMaxAgeDays)
        // Runs resolve fresh, never from the preview's cache (E20, E24).
        let runResolver = CollectionResolver(
            fileSystem: reader, permissions: permissions, bookmarks: bookmarks, clock: clock, home: paths.userHome,
            cacheLifetime: 0, defaultMaxAgeDays: defaultMaxAgeDays)
        let fileNames = FileNameRenderer()
        let constraints = TargetConstraintChecker()
        let schedules = ScheduleCalculator()
        let notifier = UserNotificationNotifier()
        let privilegedReader = XPCPrivilegedFileReader(
            configuration: .forBundleIdentifier(environment.bundleIdentifier), processRunner: SystemProcessRunner())

        // MARK: Runs and triggers
        let executor = RunExecutor(
            dependencies: RunDependencies(
                resolver: runResolver, fileNames: fileNames, retention: RetentionPlanner(), constraints: constraints,
                images: diskImages, destinations: destinations, fileReader: reader, fileWriter: writer,
                fileCopier: copier, volumes: volumes, secrets: secrets, settings: settings, history: history,
                // Without an installed helper, root entries are skipped with a warning.
                privilegedFiles: privilegedReader, clock: clock, paths: paths, environment: environment.runEnvironment,
                activity: ProcessInfoRunActivity()))
        // Shared with the command-line tool, so the two never back up the same collection at once.
        let runLock = CollectionRunLock(temporaryRoot: paths.temporaryRoot)
        let lockedExecutor = LockingRunExecutor(base: executor, lock: runLock)
        let runner = ObservedRunExecutor(base: lockedExecutor, settings: settings) { notice in
            await notifier.post(notice.notice, link: notice.link)
        }
        let triggers = TriggerCoordinator(
            clock: clock, runner: runner, history: history,
            volumes: PreMountedVolumeFilter(base: volumeEvents, volumes: volumes),
            reachability: PathReachabilityObserver(), systemEvents: WorkspaceEventObserver(), calculator: schedules)

        let services = ServiceContainer(
            paths: paths, clock: clock, collections: collections, settings: settings, history: history,
            fileSystem: reader, fileWriter: writer, fileCopier: copier, bookmarks: bookmarks, volumes: volumes,
            permissions: permissions, diskImages: diskImages, secrets: secrets, passwordAssistant: PasswordAssistant(),
            destinations: destinations, networkDiscovery: BonjourNetworkDiscovery(), volumeEvents: volumeEvents,
            notifier: notifier, loginItem: LoginItemManager(), privilegedReader: privilegedReader,
            resolver: previewResolver, ruleSuggester: RuleSuggester(), treeEditor: TreeEditor(), fileNames: fileNames,
            constraints: constraints, schedules: schedules, triggers: triggers, runner: runner)
        AppLog.lifecycle.info(
            "Services built for \(environment.bundleIdentifier, privacy: .public), isolated home: \(environment.isIsolatedHome, privacy: .public), root \(paths.root.path(percentEncoded: false), privacy: .private)"
        )
        return AppComposition(
            environment: environment, services: services, executor: executor, runner: runner, triggers: triggers,
            runLock: runLock, defaultMaxAge: defaultMaxAge)
    }
}
