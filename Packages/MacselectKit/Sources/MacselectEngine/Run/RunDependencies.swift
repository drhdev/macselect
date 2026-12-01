import Foundation
import MacselectModel
import MacselectPorts

/// Facts about the running app that end up in file names, the manifest and the README.
/// Supplied by the composition root so the engine never asks the system itself.
public struct RunEnvironment: Hashable, Sendable {
    /// Computer name for `{host}` and the manifest.
    public var hostName: String
    /// Version of macselect written into the manifest.
    public var appVersion: String

    public init(hostName: String, appVersion: String) {
        self.hostName = hostName
        self.appVersion = appVersion
    }
}

/// Everything the run pipeline talks to. Only ports and facades, never concrete adapters (CLAUDE.md §4).
public struct RunDependencies: Sendable {
    /// Resolved once at the start of every run. Must return a fresh result, not a cached one: the
    /// composition root passes a resolver of its own with caching turned off (`cacheLifetime: 0`),
    /// separate from the one that serves the debounced preview.
    public var resolver: any CollectionResolving
    public var fileNames: any FileNameRendering
    public var retention: any RetentionPlanning
    public var constraints: any TargetConstraintChecking
    public var images: any DiskImageServicing
    public var destinations: any DestinationResolving
    public var fileReader: any FileSystemReading
    public var fileWriter: any FileWriting
    public var fileCopier: any FileCopying
    public var volumes: any VolumeInfoProviding
    public var secrets: any SecretStoring
    public var settings: any SettingsStoring
    public var history: any HistoryStoring
    /// The root helper client; `nil` when the build has none. Root entries are then skipped with a warning.
    public var privilegedFiles: (any PrivilegedFileReading)?
    public var clock: any WallClock
    public var paths: AppPaths
    public var environment: RunEnvironment
    /// Keeps the Mac awake while a run is active.
    public var activity: any RunActivityAsserting

    public init(
        resolver: any CollectionResolving,
        fileNames: any FileNameRendering,
        retention: any RetentionPlanning,
        constraints: any TargetConstraintChecking,
        images: any DiskImageServicing,
        destinations: any DestinationResolving,
        fileReader: any FileSystemReading,
        fileWriter: any FileWriting,
        fileCopier: any FileCopying,
        volumes: any VolumeInfoProviding,
        secrets: any SecretStoring,
        settings: any SettingsStoring,
        history: any HistoryStoring,
        privilegedFiles: (any PrivilegedFileReading)?,
        clock: any WallClock,
        paths: AppPaths,
        environment: RunEnvironment,
        activity: any RunActivityAsserting = NoRunActivity()
    ) {
        self.resolver = resolver
        self.fileNames = fileNames
        self.retention = retention
        self.constraints = constraints
        self.images = images
        self.destinations = destinations
        self.fileReader = fileReader
        self.fileWriter = fileWriter
        self.fileCopier = fileCopier
        self.volumes = volumes
        self.secrets = secrets
        self.settings = settings
        self.history = history
        self.privilegedFiles = privilegedFiles
        self.clock = clock
        self.paths = paths
        self.environment = environment
        self.activity = activity
    }
}
