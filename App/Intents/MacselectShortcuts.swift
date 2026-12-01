import AppIntents

/// The App Shortcut offered in Shortcuts and Spotlight without any setup.
nonisolated struct MacselectShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: BackUpCollectionIntent(),
            phrases: [
                "Back up \(\.$collection) with \(.applicationName)",
                "Back up with \(.applicationName)",
            ],
            shortTitle: "Back Up Collection",
            systemImageName: "externaldrive.badge.timemachine")
    }
}
