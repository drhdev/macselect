import Foundation

/// An app whose settings file `~/Library/Preferences/<bundle identifier>.plist` the "App Settings" template
/// can add (concept §4.2). Only apps whose file exists on this Mac are offered. These are the user's own
/// source files, not macselect's, so the path is a source path like any other (CLAUDE.md §4 covers
/// macselect's own files through `AppPaths`).
nonisolated struct AppPreferenceCandidate: Identifiable, Hashable, Sendable {
    /// The app's name as shown to the user; app names are not translated.
    let name: String
    let bundleIdentifier: String

    var id: String { bundleIdentifier }

    /// The settings file, abbreviated with `~`.
    var path: String { "~/Library/Preferences/\(bundleIdentifier).plist" }

    /// Apps whose preference file holds settings people tend to miss after a reinstall.
    static let all: [AppPreferenceCandidate] = [
        AppPreferenceCandidate(name: "Finder", bundleIdentifier: "com.apple.finder"),
        AppPreferenceCandidate(name: "Dock", bundleIdentifier: "com.apple.dock"),
        AppPreferenceCandidate(name: "Terminal", bundleIdentifier: "com.apple.Terminal"),
        AppPreferenceCandidate(name: "iTerm2", bundleIdentifier: "com.googlecode.iterm2"),
        AppPreferenceCandidate(name: "BBEdit", bundleIdentifier: "com.barebones.bbedit"),
        AppPreferenceCandidate(name: "Sublime Text", bundleIdentifier: "com.sublimetext.4"),
        AppPreferenceCandidate(name: "Rectangle", bundleIdentifier: "com.knollsoft.Rectangle"),
        AppPreferenceCandidate(name: "Moom", bundleIdentifier: "com.manytricks.Moom"),
        AppPreferenceCandidate(name: "Raycast", bundleIdentifier: "com.raycast.macos"),
        AppPreferenceCandidate(name: "Bartender", bundleIdentifier: "com.surteesstudios.Bartender"),
        AppPreferenceCandidate(name: "Hammerspoon", bundleIdentifier: "org.hammerspoon.Hammerspoon"),
        AppPreferenceCandidate(name: "Keyboard Maestro", bundleIdentifier: "com.stairways.keyboardmaestro.editor"),
        AppPreferenceCandidate(name: "Transmit", bundleIdentifier: "com.panic.Transmit"),
        AppPreferenceCandidate(name: "Tower", bundleIdentifier: "com.fournova.Tower3"),
        AppPreferenceCandidate(name: "VLC", bundleIdentifier: "org.videolan.vlc"),
    ]
}
