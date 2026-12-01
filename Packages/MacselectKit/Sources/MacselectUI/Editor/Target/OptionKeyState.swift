import AppKit

/// Reads whether ⌥ is held at the moment of a drop. SwiftUI's drop API reports no modifier keys, and
/// modifier change events are not guaranteed to arrive while a drag session tracks the mouse, so this asks
/// AppKit for the current key state (CLAUDE.md 3: AppKit only where SwiftUI offers nothing, in its own file).
enum OptionKeyState {
    /// Whether the Option key is pressed right now.
    @MainActor static var isPressed: Bool {
        NSEvent.modifierFlags.contains(.option)
    }
}
