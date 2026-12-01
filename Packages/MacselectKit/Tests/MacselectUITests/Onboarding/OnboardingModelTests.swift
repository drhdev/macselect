import Foundation
import MacselectModel
import MacselectPorts
import MacselectTestSupport
import Testing

@testable import MacselectUI

@MainActor
@Suite("Setup assistant")
struct OnboardingModelTests {
    private let home = ServiceContainer.preview.paths.userHome

    private func makeModel(
        fileSystem: InMemoryFileSystem = InMemoryFileSystem(), secrets: InMemorySecretStore = InMemorySecretStore(),
        settings: InMemorySettingsStore = InMemorySettingsStore(),
        collections: InMemoryCollectionStore = InMemoryCollectionStore()
    ) -> OnboardingModel {
        var services = ServiceContainer.preview(collections: [])
        services.fileSystem = fileSystem
        services.secrets = secrets
        services.settings = settings
        services.collections = collections
        return OnboardingModel(appModel: AppModel(services: services))
    }

    @Test func stepsMoveForwardAndBackWithinBounds() {
        let model = makeModel()
        #expect(model.step == .welcome)
        model.back()
        #expect(model.step == .welcome)
        for _ in 0..<5 { model.next() }
        #expect(model.step == .password)
        #expect(model.isLastStep)
        model.back()
        #expect(model.step == .destination)
    }

    @Test func suggestionsDependOnFilesOnThisMac() async {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addDirectory("/Users/preview/.ssh")
        let model = makeModel(fileSystem: fileSystem)
        await model.loadSuggestionAvailability()
        #expect(model.isAvailable(.sshKeys))
        #expect(!model.isAvailable(.dotfiles))

        model.toggle(.dotfiles)
        #expect(model.entries.isEmpty)
        model.toggle(.sshKeys)
        #expect(model.isAdded(.sshKeys))
        #expect(model.entries.first?.nodes.count == 1)
        model.toggle(.sshKeys)
        #expect(model.entries.isEmpty)
    }

    @Test func dotfilesCardAddsOnlyExistingFiles() {
        let nodes = OnboardingSuggestion.dotfiles.nodes(existingPaths: ["~/.zshrc", "~/.gitconfig"])
        guard case .folder(let folder) = nodes.first else {
            Issue.record("expected a folder")
            return
        }
        #expect(folder.children.count == 2)
    }

    @Test func droppedFilesAreAddedOnceWithTildePaths() async {
        let model = makeModel()
        let url = home.appending(path: "Documents/licence.txt")
        await model.add([url, url])
        await model.add([url])
        #expect(model.entries.count == 1)
        guard case .item(let item) = model.entries.first?.nodes.first else {
            Issue.record("expected an item")
            return
        }
        #expect(item.source.path == "~/Documents/licence.txt")
    }

    @Test func finishStoresPasswordSettingsAndCollection() async throws {
        let fileSystem = InMemoryFileSystem()
        await fileSystem.addDirectory("/Users/preview/.ssh")
        let secrets = InMemorySecretStore()
        let settings = InMemorySettingsStore()
        let collections = InMemoryCollectionStore()
        let model = makeModel(fileSystem: fileSystem, secrets: secrets, settings: settings, collections: collections)
        await model.loadSuggestionAvailability()
        model.toggle(.sshKeys)
        model.destinationChoice = .folder(home.appending(path: "Backups", directoryHint: .isDirectory))
        model.password = "korrekt-pferd-1"
        model.confirmation = "korrekt-pferd-1"
        #expect(model.passwordValidation == .acceptable)

        let collection = try #require(await model.finish())

        #expect(collection.destinations.count == 1)
        #expect(await collections.loadAll().collections.map(\.id) == [collection.id])
        let stored = try #require(try await secrets.secret(for: .imagePassword(.default, version: 1)))
        #expect(stored.matches(SecretData("korrekt-pferd-1")))
        let savedSettings = try await settings.load()
        #expect(savedSettings.onboardingCompleted)
        #expect(savedSettings.defaultPasswordVersion == 1)
        #expect(model.appModel.selectedCollectionID == collection.id)
        #expect(model.password.isEmpty && model.confirmation.isEmpty)
    }

    @Test func finishRefusesMismatchingPasswords() async throws {
        let secrets = InMemorySecretStore()
        let model = makeModel(secrets: secrets)
        model.password = "korrekt-pferd-1"
        model.confirmation = "korrekt-pferd-2"
        #expect(model.passwordValidation == .mismatch)
        #expect(await model.finish() == nil)
        #expect(await secrets.storedKeys.isEmpty)
    }

    @Test func skipMarksTheAssistantAsDone() async throws {
        let settings = InMemorySettingsStore()
        let model = makeModel(settings: settings)
        await model.skip()
        #expect(try await settings.load().onboardingCompleted)
        #expect(model.appModel.settings.onboardingCompleted)
    }

    @Test func generatedPasswordFillsBothFieldsAndIsShown() {
        let model = makeModel()
        model.generatePassword()
        #expect(model.password == model.confirmation)
        #expect(model.generatedPassword == model.password)
        #expect(model.strength == .strong)
        model.password = "other"
        #expect(model.generatedPassword == nil)
    }
}
