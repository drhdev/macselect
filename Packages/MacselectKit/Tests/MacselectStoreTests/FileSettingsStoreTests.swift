import Foundation
import MacselectModel
import MacselectPorts
import Testing

@testable import MacselectStore

@Suite("FileSettingsStore")
struct FileSettingsStoreTests {
    let environment = StoreTestEnvironment()

    @Test func missingFileYieldsDefaults() async throws {
        #expect(try await environment.settingsStore().load() == AppSettings())
    }

    @Test func savedSettingsLoadAgain() async throws {
        let settings = AppSettings(
            defaultPasswordVersion: 3, notifications: .init(onSuccess: false), splitOrientation: .stacked,
            showHiddenFiles: true, onboardingCompleted: true, defaultMaxAgeDays: 14)
        try await environment.settingsStore().save(settings)

        #expect(try await environment.settingsStore().load() == settings)
        #expect(await environment.fileSystem.ownerOnly(at: environment.paths.settingsFile) == true)
        #expect(await environment.fileSystem.ownerOnly(at: environment.paths.root) == true)
    }

    @Test func damagedFileIsQuarantinedOnceThenDefaultsLoad() async throws {
        let store = environment.settingsStore()
        await environment.fileSystem.memory.addFile(environment.paths.settingsFile.path(), contents: Data("{oops".utf8))

        await #expect(throws: MacselectError.collectionFileCorrupt(fileName: "settings.json")) {
            try await store.load()
        }
        let quarantined = await environment.paths(below: environment.paths.quarantineDirectory)
        #expect(quarantined.count == 1)
        #expect(await environment.text(at: URL(filePath: try #require(quarantined.first))) == "{oops")
        #expect(try await store.load() == AppSettings())
    }

    @Test func newerFileIsNeverOverwritten() async throws {
        let store = environment.settingsStore()
        let json = #"{"schemaVersion": 5, "showHiddenFiles": true}"#
        await environment.fileSystem.memory.addFile(environment.paths.settingsFile.path(), contents: Data(json.utf8))

        await #expect(throws: MacselectError.unsupportedSchemaVersion(5)) { try await store.load() }
        await #expect(throws: MacselectError.unsupportedSchemaVersion(5)) { try await store.save(AppSettings()) }
        #expect(await environment.text(at: environment.paths.settingsFile) == json)
    }

    @Test func unknownFieldsAndMissingFieldsAreTolerated() async throws {
        let json = #"{"showHiddenFiles": true, "somethingElse": 1}"#
        await environment.fileSystem.memory.addFile(environment.paths.settingsFile.path(), contents: Data(json.utf8))

        let settings = try await environment.settingsStore().load()
        #expect(settings.showHiddenFiles)
        #expect(settings.notifications == AppSettings.Notifications())
    }
}
