import Foundation
import MacselectModel
import MacselectPorts
import Observation

/// State and actions of the setup assistant: four steps, every one skippable (concept §6.3).
/// All side effects go through the services of the app model.
@Observable
final class OnboardingModel {
    enum Step: Int, CaseIterable, Hashable, Comparable {
        case welcome, what, destination, password

        static func < (lhs: Step, rhs: Step) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Something the user added in the "What?" step: a suggestion card or dropped files.
    struct Entry: Identifiable, Hashable {
        let id = UUID()
        var title: String
        var symbolName: String
        var nodes: [TreeNode]
        var suggestion: OnboardingSuggestion?
    }

    @ObservationIgnored let appModel: AppModel
    private var services: ServiceContainer { appModel.services }

    private(set) var step: Step = .welcome

    // MARK: What
    private(set) var entries: [Entry] = []
    /// Candidate paths of the suggestion cards that exist on this Mac.
    private(set) var existingSuggestionPaths: Set<String> = []

    // MARK: Where
    private(set) var volumes: [VolumeInfo] = []
    private(set) var servers: [DiscoveredServer] = []
    var destinationChoice: OnboardingDestinationChoice?
    var shareName = ""
    var shareUsername = ""
    var sharePassword = ""

    // MARK: Password
    var password = "" { didSet { passwordChanged() } }
    var confirmation = ""
    private(set) var strength: PasswordStrength?
    private(set) var generatedPassword: String?

    // MARK: Result
    private(set) var isWorking = false
    var error: MacselectError?
    /// Set after finishing when an entry of the new collection needs Full Disk Access.
    private(set) var needsFullDiskAccessHint = false

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    // MARK: Navigation

    var isFirstStep: Bool { step == .welcome }
    var isLastStep: Bool { step == .password }

    func next() {
        guard let following = Step(rawValue: step.rawValue + 1) else { return }
        step = following
    }

    func back() {
        guard let previous = Step(rawValue: step.rawValue - 1) else { return }
        step = previous
    }

    var passwordValidation: PasswordValidation {
        PasswordValidation.check(password: password, confirmation: confirmation, strength: strength)
    }

    /// The destination built from the current choice, `nil` while none or incomplete.
    var destination: Destination? {
        destinationChoice?.destination(
            shareName: shareName, username: shareUsername, home: services.paths.userHome)
    }

    // MARK: What

    /// Checks which suggestion cards make sense on this Mac. Read-only.
    func loadSuggestionAvailability() async {
        var existing: Set<String> = []
        for path in OnboardingSuggestion.allCases.flatMap(\.candidatePaths) {
            let url = SourceRef(path: path).resolvedURL(home: services.paths.userHome)
            if await services.fileSystem.itemExists(at: url) { existing.insert(path) }
        }
        existingSuggestionPaths = existing
    }

    func isAvailable(_ suggestion: OnboardingSuggestion) -> Bool {
        !suggestion.nodes(existingPaths: existingSuggestionPaths).isEmpty
    }

    func isAdded(_ suggestion: OnboardingSuggestion) -> Bool {
        entries.contains { $0.suggestion == suggestion }
    }

    /// Adds a suggestion card, or removes it again when it is already added.
    func toggle(_ suggestion: OnboardingSuggestion) {
        if let index = entries.firstIndex(where: { $0.suggestion == suggestion }) {
            entries.remove(at: index)
            return
        }
        let nodes = suggestion.nodes(existingPaths: existingSuggestionPaths)
        guard !nodes.isEmpty else { return }
        entries.append(
            Entry(
                title: String(localized: suggestion.title), symbolName: suggestion.symbolName, nodes: nodes,
                suggestion: suggestion))
    }

    /// Apps whose settings file exists on this Mac, for the "App Settings" card.
    var availableAppPreferences: [AppPreferenceCandidate] {
        AppPreferenceCandidate.all.filter { existingSuggestionPaths.contains($0.path) }
    }

    /// The settings files of the "App Settings" card that are added, empty when the card is not added.
    var selectedAppPreferencePaths: Set<String> {
        guard let entry = entries.first(where: { $0.suggestion == .appPreferences }) else { return [] }
        return Set(
            TargetTreeLookup.allNodes(in: entry.nodes).compactMap { node in
                if case .item(let item) = node { return item.source.path }
                return nil
            })
    }

    /// Adds the settings files of the chosen apps as the "App Settings" card, replacing an earlier choice.
    /// An empty choice removes the card.
    func setAppPreferences(_ paths: Set<String>) {
        entries.removeAll { $0.suggestion == .appPreferences }
        let suggestion = OnboardingSuggestion.appPreferences
        let nodes = suggestion.nodes(existingPaths: existingSuggestionPaths, selectedPaths: paths)
        guard !nodes.isEmpty else { return }
        entries.append(
            Entry(
                title: String(localized: suggestion.title), symbolName: suggestion.symbolName, nodes: nodes,
                suggestion: suggestion))
    }

    /// Adds dropped files and folders as fixed items with a bookmark, skipping ones already added.
    func add(_ urls: [URL]) async {
        let home = services.paths.userHome
        var known = Set(entries.flatMap(\.nodes).compactMap(Self.sourcePath(of:)))
        for url in urls where url.isFileURL {
            let reference = SourceRef(url: url, home: home)
            guard known.insert(reference.path).inserted else { continue }
            let bookmark = try? await services.bookmarks.makeBookmark(for: url)
            let isDirectory = (try? await services.fileSystem.item(at: url))?.isDirectory ?? url.hasDirectoryPath
            let node = TreeNode.item(ItemNode(source: SourceRef(path: reference.path, bookmark: bookmark)))
            entries.append(
                Entry(
                    title: reference.displayName, symbolName: isDirectory ? "folder" : "doc", nodes: [node],
                    suggestion: nil))
        }
    }

    func remove(_ entry: Entry) {
        entries.removeAll { $0.id == entry.id }
    }

    private static func sourcePath(of node: TreeNode) -> String? {
        if case .item(let item) = node { return item.source.path }
        return nil
    }

    // MARK: Where

    /// Connected external and removable drives.
    func loadVolumes() async {
        volumes = await services.volumes.mountedVolumes().filter { !$0.isInternal && !$0.isNetwork }
    }

    /// Follows Bonjour discovery while the calling task runs; the step view cancels it when it disappears.
    func observeServers() async {
        for await found in services.networkDiscovery.servers() {
            servers = found.filter(\.offersSMB)
        }
    }

    // MARK: Password

    func generatePassword() {
        let generated = services.passwordAssistant.generatePassword()
        let text = generated.revealedText
        password = text
        confirmation = text
        generatedPassword = text
    }

    private func passwordChanged() {
        strength = password.isEmpty ? nil : services.passwordAssistant.strength(of: SecretData(password))
        if password != generatedPassword { generatedPassword = nil }
    }

    // MARK: Finish

    /// Skips the assistant; it is not shown again.
    func skip() async {
        var settings = appModel.settings
        settings.onboardingCompleted = true
        do {
            try await services.settings.save(settings)
            appModel.settings = settings
        } catch {
            self.error = error
        }
    }

    /// Stores the default password, marks the assistant as done and creates the first collection.
    /// - Returns: the new collection, `nil` when nothing was added or something failed (`error` is set).
    func finish() async -> BackupCollection? {
        guard passwordValidation.isAcceptable else { return nil }
        isWorking = true
        defer { isWorking = false }
        do {
            var settings = appModel.settings
            let version = settings.defaultPasswordVersion + 1
            try await services.secrets.store(SecretData(password), for: .imagePassword(.default, version: version))
            settings.defaultPasswordVersion = version
            settings.onboardingCompleted = true
            try await services.settings.save(settings)
            appModel.settings = settings
            clearSecrets()
            guard !entries.isEmpty else { return nil }
            let destination = destination
            try await storeShareCredential(for: destination)
            let collection = BackupCollection(
                name: String(localized: LocalizedStringResource("My Important Files", bundle: .macselectUI)),
                symbol: "lock.shield", tree: entries.flatMap(\.nodes), destinations: destination.map { [$0] } ?? [])
            try await services.collections.save(collection)
            appModel.replaceCollections(appModel.collections + [collection])
            appModel.selectedCollectionID = collection.id
            needsFullDiskAccessHint = await needsFullDiskAccess(collection)
            return collection
        } catch {
            self.error = error
            return nil
        }
    }

    private func storeShareCredential(for destination: Destination?) async throws(MacselectError) {
        defer { sharePassword = "" }
        guard case .networkShare(let url, let username?) = destination?.kind, !sharePassword.isEmpty else { return }
        try await services.secrets.store(
            SecretData(sharePassword), for: .networkCredential(url: url, username: username))
    }

    private func needsFullDiskAccess(_ collection: BackupCollection) async -> Bool {
        guard let resolved = try? await services.resolver.resolve(collection) else { return false }
        return resolved.entries.contains { $0.status == .needsFullDiskAccess }
    }

    private func clearSecrets() {
        password = ""
        confirmation = ""
        generatedPassword = nil
    }
}
