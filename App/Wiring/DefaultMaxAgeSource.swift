import MacselectPorts
import MacselectUI

/// The default maximum age for rules without their own (concept §4.4), for the resolvers. Once the app model
/// has loaded, it answers from the settings in memory, so a change in Settings shows up in the next preview
/// without reading `settings.json` on every resolution. Before that it reads the store.
final class DefaultMaxAgeSource {
    /// Set by the app delegate right after the app model is created.
    weak var appModel: AppModel?
    private let settings: any SettingsStoring

    init(settings: any SettingsStoring) {
        self.settings = settings
    }

    /// The current default in days, or `nil` for none (also when the settings cannot be read).
    func value() async -> Int? {
        if let appModel, appModel.isLoaded { return appModel.settings.defaultMaxAgeDays }
        return try? await settings.load().defaultMaxAgeDays
    }
}
