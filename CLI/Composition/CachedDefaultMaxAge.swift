import MacselectPorts

/// The default maximum age for rules without their own (concept §4.4), read from the settings once per process.
/// The tool is short-lived, so later resolutions reuse the first value instead of reading `settings.json` again.
actor CachedDefaultMaxAge {
    private let settings: any SettingsStoring
    private var loading: Task<Int?, Never>?

    init(settings: any SettingsStoring) {
        self.settings = settings
    }

    /// The default in days, or `nil` for none (also when the settings cannot be read).
    func value() async -> Int? {
        if let loading { return await loading.value }
        let settings = settings
        let task = Task { try? await settings.load().defaultMaxAgeDays }
        loading = task
        return await task.value
    }
}
