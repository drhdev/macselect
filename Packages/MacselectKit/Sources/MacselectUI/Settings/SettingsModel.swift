import Foundation
import MacselectModel
import MacselectPorts
import Observation

/// State and actions of the settings window. Settings are written through `SettingsStoring`,
/// the default password through `SecretStoring`; login item and helper change only on a user action.
@Observable
final class SettingsModel {
    @ObservationIgnored let appModel: AppModel
    private var services: ServiceContainer { appModel.services }

    // MARK: System status
    private(set) var loginItemStatus: LoginItemStatus?
    private(set) var helperStatus: HelperStatus?
    private(set) var hasFullDiskAccess: Bool?
    /// The user enabled a notification but macOS denied the permission.
    private(set) var notificationsDenied = false
    private(set) var isDefaultPasswordStored = false
    var isWorking = false
    /// Root-owned files the collections back up, found by `findRootFiles()`; the helper may read only these
    /// once the user approved them (concept §12.5).
    var rootFiles: [URL]?
    /// The number of files the user approved last time in this window.
    var approvedRootFileCount: Int?

    // MARK: Default password
    var newPassword = "" { didSet { passwordChanged() } }
    var confirmation = ""
    private(set) var strength: PasswordStrength?
    private(set) var generatedPassword: String?
    /// Set after the default password was saved, for a short confirmation.
    private(set) var passwordSaved = false

    /// The outcome of the last "Include macselect's Configuration…", shown once in the General tab.
    var configurationInclusion: ConfigurationInclusionResult?

    var error: MacselectError?
    /// The last save of the freshness warning; the next one waits for it (see `setDefaultMaxAgeDays`).
    @ObservationIgnored var freshnessSaveTask: Task<Void, Never>?

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    var settings: AppSettings { appModel.settings }

    /// A collection protected by its own password, with the version its next backups use.
    struct OwnPasswordCollection: Identifiable, Hashable {
        let id: CollectionID
        let name: String
        let version: Int
    }

    /// Collections that use their own password instead of the default one, sorted by name.
    var ownPasswordCollections: [OwnPasswordCollection] {
        appModel.collections.compactMap { collection in
            collection.action.password.collectionVersion.map {
                OwnPasswordCollection(id: collection.id, name: collection.name, version: $0)
            }
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var passwordValidation: PasswordValidation {
        PasswordValidation.check(password: newPassword, confirmation: confirmation, strength: strength)
    }

    /// Reads the status of login item, helper, Full Disk Access and the default password. Read-only.
    func refresh() async {
        loginItemStatus = await services.loginItem.status()
        helperStatus = await services.privilegedReader.helperStatus()
        hasFullDiskAccess = await services.permissions.hasFullDiskAccess()
        await refreshDefaultPasswordState()
    }

    func refreshFullDiskAccess() async {
        hasFullDiskAccess = await services.permissions.hasFullDiskAccess()
    }

    private func refreshDefaultPasswordState() async {
        let version = settings.defaultPasswordVersion
        guard version > 0 else {
            isDefaultPasswordStored = false
            return
        }
        let stored = try? await services.secrets.secret(for: .imagePassword(.default, version: version))
        isDefaultPasswordStored = stored != nil
    }

    // MARK: Notifications

    /// Turns a notification kind on or off. Asks macOS for permission only when one is switched on.
    func setNotification(_ keyPath: WritableKeyPath<AppSettings.Notifications, Bool>, enabled: Bool) async {
        var updated = settings
        updated.notifications[keyPath: keyPath] = enabled
        await save(updated)
        if enabled {
            notificationsDenied = !(await services.notifier.requestAuthorization())
        }
    }

    // MARK: Login item

    /// Registers or unregisters the app as login item; called only from the user's toggle.
    func setOpenAtLogin(_ enabled: Bool) async {
        isWorking = true
        defer { isWorking = false }
        do {
            if enabled {
                try await services.loginItem.register()
            } else {
                try await services.loginItem.unregister()
            }
        } catch {
            self.error = error
        }
        loginItemStatus = await services.loginItem.status()
    }

    // MARK: Helper

    /// Installs the root helper (approval follows in System Settings); only on a button click.
    func installHelper() async {
        await changeHelper { (services) async throws(MacselectError) in
            try await services.privilegedReader.registerHelper()
        }
    }

    func removeHelper() async {
        await changeHelper { (services) async throws(MacselectError) in
            try await services.privilegedReader.unregisterHelper()
        }
    }

    private func changeHelper(
        _ change: (ServiceContainer) async throws(MacselectError) -> Void
    ) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await change(services)
        } catch {
            self.error = error
        }
        helperStatus = await services.privilegedReader.helperStatus()
    }

    // MARK: Default password

    func generatePassword() {
        let text = services.passwordAssistant.generatePassword().revealedText
        newPassword = text
        confirmation = text
        generatedPassword = text
    }

    /// Stores the new default password under the next version. Existing images keep their password
    /// (concept §12.3); only new images use the new one.
    func saveDefaultPassword() async {
        guard passwordValidation.isAcceptable else { return }
        isWorking = true
        defer { isWorking = false }
        var updated = settings
        let version = updated.defaultPasswordVersion + 1
        do {
            try await services.secrets.store(SecretData(newPassword), for: .imagePassword(.default, version: version))
            updated.defaultPasswordVersion = version
            try await services.settings.save(updated)
            appModel.settings = updated
            newPassword = ""
            confirmation = ""
            generatedPassword = nil
            passwordSaved = true
            isDefaultPasswordStored = true
        } catch {
            self.error = error
        }
    }

    private func passwordChanged() {
        strength = newPassword.isEmpty ? nil : services.passwordAssistant.strength(of: SecretData(newPassword))
        if newPassword != generatedPassword { generatedPassword = nil }
        if !newPassword.isEmpty { passwordSaved = false }
    }

    // MARK: Saving

    func save(_ updated: AppSettings) async {
        do {
            try await services.settings.save(updated)
            appModel.settings = updated
        } catch {
            self.error = error
        }
    }
}
