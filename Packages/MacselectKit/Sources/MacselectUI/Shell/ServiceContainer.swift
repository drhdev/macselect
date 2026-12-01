import Foundation
import MacselectModel
import MacselectPorts
import SwiftUI

/// Every port and facade the UI may use. The app target fills it with the real adapters (C1);
/// previews and tests use `ServiceContainer.preview`. Views read it via `@Environment(\.services)`.
nonisolated public struct ServiceContainer: Sendable {
    // MARK: Environment
    public var paths: AppPaths
    public var clock: any WallClock

    // MARK: Storage
    public var collections: any CollectionStoring
    public var settings: any SettingsStoring
    public var history: any HistoryStoring

    // MARK: Files
    public var fileSystem: any FileSystemReading
    public var fileWriter: any FileWriting
    public var fileCopier: any FileCopying
    public var bookmarks: any BookmarkResolving
    public var volumes: any VolumeInfoProviding
    public var permissions: any PermissionChecking
    public var diskImages: any DiskImageServicing

    // MARK: Secrets
    public var secrets: any SecretStoring
    public var passwordAssistant: any PasswordAssisting

    // MARK: Destinations and observation
    public var destinations: any DestinationResolving
    public var networkDiscovery: any NetworkDiscovering
    public var volumeEvents: any VolumeObserving

    // MARK: System
    public var notifier: any Notifying
    public var loginItem: any LoginItemManaging
    public var privilegedReader: any PrivilegedFileReading

    // MARK: Facades
    public var resolver: any CollectionResolving
    public var ruleSuggester: any RuleSuggesting
    public var treeEditor: any TreeEditing
    public var fileNames: any FileNameRendering
    public var constraints: any TargetConstraintChecking
    public var schedules: any ScheduleCalculating
    public var triggers: any TriggerCoordinating
    public var runner: any RunExecuting

    public init(
        paths: AppPaths, clock: any WallClock, collections: any CollectionStoring, settings: any SettingsStoring,
        history: any HistoryStoring, fileSystem: any FileSystemReading, fileWriter: any FileWriting,
        fileCopier: any FileCopying, bookmarks: any BookmarkResolving, volumes: any VolumeInfoProviding,
        permissions: any PermissionChecking, diskImages: any DiskImageServicing, secrets: any SecretStoring,
        passwordAssistant: any PasswordAssisting, destinations: any DestinationResolving,
        networkDiscovery: any NetworkDiscovering, volumeEvents: any VolumeObserving, notifier: any Notifying,
        loginItem: any LoginItemManaging, privilegedReader: any PrivilegedFileReading,
        resolver: any CollectionResolving, ruleSuggester: any RuleSuggesting, treeEditor: any TreeEditing,
        fileNames: any FileNameRendering, constraints: any TargetConstraintChecking,
        schedules: any ScheduleCalculating, triggers: any TriggerCoordinating, runner: any RunExecuting
    ) {
        self.paths = paths
        self.clock = clock
        self.collections = collections
        self.settings = settings
        self.history = history
        self.fileSystem = fileSystem
        self.fileWriter = fileWriter
        self.fileCopier = fileCopier
        self.bookmarks = bookmarks
        self.volumes = volumes
        self.permissions = permissions
        self.diskImages = diskImages
        self.secrets = secrets
        self.passwordAssistant = passwordAssistant
        self.destinations = destinations
        self.networkDiscovery = networkDiscovery
        self.volumeEvents = volumeEvents
        self.notifier = notifier
        self.loginItem = loginItem
        self.privilegedReader = privilegedReader
        self.resolver = resolver
        self.ruleSuggester = ruleSuggester
        self.treeEditor = treeEditor
        self.fileNames = fileNames
        self.constraints = constraints
        self.schedules = schedules
        self.triggers = triggers
        self.runner = runner
    }
}

// MARK: - Environment

extension EnvironmentValues {
    /// The services of the running app. Defaults to the in-memory preview services, so a missing injection
    /// never touches the real system.
    @Entry public var services: ServiceContainer = .preview
}
