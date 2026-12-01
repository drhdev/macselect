import AppKit

/// "Show in Finder": SwiftUI has no API to select files in a Finder window, so this wraps `NSWorkspace`
/// in its own file (CLAUDE.md §3). Only reveals, never opens or changes the files.
enum FinderReveal {
    static func reveal(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
