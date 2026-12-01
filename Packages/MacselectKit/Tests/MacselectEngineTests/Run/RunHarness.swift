import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport

@testable import MacselectEngine

/// Fakes wired into a `RunExecutor`. Everything lives in memory (Stage 1).
struct RunHarness {
    static let password = SecretData("correct horse battery staple")
    static let hostName = "TestMac"

    let fileSystem = InMemoryFileSystem()
    let files: ObservedFileOperations
    let images: FakeDiskImageService
    let destinations: FakeDestinationResolver
    let secrets = InMemorySecretStore(secrets: [.imagePassword(.default, version: 0): RunHarness.password])
    let settings = InMemorySettingsStore()
    let history = InMemoryHistoryStore()
    let helper: FakePrivilegedFileReader
    let volumes = FakeVolumeInfoProvider()
    let clock = ManualClock()
    let paths = AppPaths(
        root: URL(filePath: "/App", directoryHint: .isDirectory),
        userHome: URL(filePath: "/Users/test", directoryHint: .isDirectory),
        temporaryRoot: URL(filePath: "/Temp", directoryHint: .isDirectory))

    init(helperStatus: HelperStatus = .installed(version: "1.0")) {
        files = ObservedFileOperations(fileSystem: fileSystem)
        images = FakeDiskImageService(fileSystem: fileSystem)
        destinations = FakeDestinationResolver(fileSystem: fileSystem)
        helper = FakePrivilegedFileReader(fileSystem: fileSystem, status: helperStatus)
    }

    func executor(
        resolved: ResolvedCollection? = nil, resolverError: MacselectError? = nil,
        constraints: any TargetConstraintChecking = StubConstraintChecker(),
        retention: any RetentionPlanning = RetentionPlanner(),
        fileNames: any FileNameRendering = FileNameRenderer(), withHelper: Bool = true,
        activity: any RunActivityAsserting = NoRunActivity()
    ) -> RunExecutor {
        RunExecutor(
            dependencies: RunDependencies(
                resolver: StubCollectionResolver(result: resolved, error: resolverError),
                fileNames: fileNames, retention: retention, constraints: constraints, images: images,
                destinations: destinations, fileReader: fileSystem, fileWriter: files, fileCopier: files,
                volumes: volumes, secrets: secrets, settings: settings, history: history,
                privilegedFiles: withHelper ? helper : nil, clock: clock, paths: paths,
                environment: RunEnvironment(hostName: Self.hostName, appVersion: "1.0-test"), activity: activity))
    }

    // MARK: Fixtures

    /// A collection with the given destinations and an action whose file names are predictable.
    static func collection(
        name: String = "Notes", destinations: [Destination] = [Destination(kind: .localFolder(SourceRef(path: "/A")))],
        action: Action = Action(fileNameTemplate: "{collection}_{counter}.dmg", verification: .quick),
        tree: [TreeNode] = []
    ) -> BackupCollection {
        BackupCollection(name: name, tree: tree, action: action, destinations: destinations)
    }

    /// A destination backed by the folder `/Backups/<name>`.
    func destination(
        _ name: String, retention: Retention = .keepAll, availability: DestinationAvailability? = nil
    ) async -> Destination {
        let destination = Destination(kind: .localFolder(SourceRef(path: "/Backups/\(name)")), retention: retention)
        await destinations.configure(
            destination.id, folder: URL(filePath: "/Backups/\(name)", directoryHint: .isDirectory),
            availability: availability)
        return destination
    }

    /// A network volume: never used for building in place.
    static let networkVolume = VolumeInfo(
        name: "NAS", uuid: nil, mountPoint: URL(filePath: "/Volumes/NAS"), fileSystem: .smb,
        availableBytes: 100_000_000_000, totalBytes: 200_000_000_000, isInternal: false, isRemovable: false,
        isNetwork: true)

    /// Adds source files and returns a resolution pointing at them.
    func resolution(
        for collection: BackupCollection, files: [String: String], status: [String: EntryStatus] = [:],
        modified: Date = Date(timeIntervalSince1970: 1_790_000_000)
    ) async -> ResolvedCollection {
        var entries: [ResolvedEntry] = []
        for (target, content) in files.sorted(by: { $0.key < $1.key }) {
            let source = "/Users/test/Sources/\(target)"
            await fileSystem.addFile(source, contents: Data(content.utf8), modified: modified)
            entries.append(
                ResolvedEntry(
                    nodeID: NodeID(), sourceURL: URL(filePath: source), targetPath: target, isDirectory: false,
                    size: Int64(content.utf8.count), modificationDate: modified, status: status[target] ?? .ok))
        }
        return ResolvedCollection(collectionID: collection.id, resolvedAt: clock.now, entries: entries)
    }

    /// Runs and returns all snapshots; the last one carries the outcome.
    @discardableResult
    static func run(_ executor: RunExecutor, _ request: RunRequest) async -> [RunProgress] {
        var snapshots: [RunProgress] = []
        for await snapshot in executor.run(request) { snapshots.append(snapshot) }
        return snapshots
    }

    static func request(_ collection: BackupCollection, password: SecretData? = nil) -> RunRequest {
        RunRequest(collection: collection, trigger: .manual, password: password)
    }

    // MARK: Assertions

    /// Paths below `/Temp` and below every destination that end in `.partial` or are staging folders.
    func leftovers() async -> [String] {
        let all = await fileSystem.allPaths()
        return all.filter { path in
            path.hasPrefix("/Temp/Images/") || path.hasSuffix(".partial") || path.contains(".macselect-")
                || path.hasPrefix("/Volumes/")
        }
    }

    /// Nothing attached, nothing left in the temporary folder or at destinations, every session released.
    func isClean() async -> Bool {
        let attached = await images.attachedCount
        let prepared = await destinations.preparedCount
        let released = await destinations.releasedCount
        let remaining = await leftovers()
        return attached == 0 && prepared == released && remaining.isEmpty
    }

    func records(_ collection: BackupCollection) async -> [RunRecord] {
        (try? await history.records(for: collection.id, limit: 100)) ?? []
    }
}

extension Array where Element == RunProgress {
    var outcome: RunOutcome? { last?.outcome }
}
