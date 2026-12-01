import AppKit

/// AppKit bridge for the menu bar extra: SwiftUI offers no way to bring the app forward or to quit it
/// (CLAUDE.md §3: AppKit only where SwiftUI has nothing, in its own file).
enum AppActivation {
    /// Brings the app to the front after opening a window from the menu bar.
    static func activate() {
        NSApplication.shared.activate()
    }

    /// Quits the app through the normal termination path, so running runs are handled by the app delegate.
    static func quit() {
        NSApplication.shared.terminate(nil)
    }
}
