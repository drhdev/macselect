import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport

extension ServiceContainer {
    /// In-memory services with sample collections, for `#Preview` and UI tests. Touches nothing on disk.
    nonisolated public static var preview: ServiceContainer { preview(collections: SampleCollections.all) }

    /// In-memory services with the given collections.
    nonisolated public static func preview(collections: [BackupCollection]) -> ServiceContainer {
        let fileSystem = InMemoryFileSystem()
        let home = URL(filePath: "/Users/vorschau", directoryHint: .isDirectory)
        let paths = AppPaths(
            root: URL(filePath: "/Vorschau/macselect-dev", directoryHint: .isDirectory), userHome: home,
            temporaryRoot: URL(filePath: "/Vorschau/tmp", directoryHint: .isDirectory))
        return ServiceContainer(
            paths: paths, clock: ManualClock(), collections: InMemoryCollectionStore(collections: collections),
            settings: InMemorySettingsStore(), history: InMemoryHistoryStore(), fileSystem: fileSystem,
            fileWriter: fileSystem, fileCopier: fileSystem, bookmarks: FakeBookmarkResolver(),
            volumes: FakeVolumeInfoProvider(), permissions: FakePermissionChecker(),
            diskImages: FakeDiskImageService(fileSystem: fileSystem), secrets: InMemorySecretStore(),
            passwordAssistant: FakePasswordAssistant(),
            destinations: FakeDestinationResolver(fileSystem: fileSystem), networkDiscovery: FakeNetworkDiscovery(),
            volumeEvents: FakeVolumeObserver(), notifier: RecordingNotifier(), loginItem: FakeLoginItemManager(),
            privilegedReader: FakePrivilegedFileReader(fileSystem: fileSystem), resolver: StubCollectionResolver(),
            ruleSuggester: StubRuleSuggester(), treeEditor: StubTreeEditor(), fileNames: StubFileNameRenderer(),
            constraints: StubConstraintChecker(), schedules: StubScheduleCalculator(),
            triggers: RecordingTriggerCoordinator(), runner: StubRunExecutor())
    }
}
