import SwiftUI

/// Decides when the editor's arrow-key menu items (⌘→, ⌘←, ⌘↑, ⌥⌘→) are off: while a text field is being
/// edited, where these keys move the insertion point, and while a sheet or popover of the window is up. Menu
/// key equivalents fire before the text field sees the key, so the items must be disabled, not just ignored.
enum TextEditingShortcutGate {
    /// Whether the arrow-key menu items are disabled.
    /// - Parameters:
    ///   - isEditingText: a text field of the key window has focus (`FocusedValues.isEditingText`).
    ///   - isModalPresented: a sheet of the window is up (`FocusedValues.isModalPresented`).
    ///   - header: the header state of the focused window, for its sheets and popovers.
    ///   - editor: the editor of the focused window, for the Go to Folder sheet.
    /// - Returns: `true` when the arrow-key menu items must be disabled.
    static func blocksArrowShortcuts(
        isEditingText: Bool, isModalPresented: Bool, header: HeaderModel?, editor: EditorModel?
    ) -> Bool {
        if isEditingText || isModalPresented { return true }
        if editor?.isGoToFolderPresented == true { return true }
        guard let header else { return false }
        return header.isOptionsPresented || header.isWherePresented || header.isWhenPresented
            || header.isHistoryPresented || header.passwordPromptCollection != nil
    }
}

// MARK: - Focused values

extension FocusedValues {
    /// `true` while a text field marked with `editsText()` has focus.
    @Entry var isEditingText: Bool?
    /// `true` while a sheet marked with `presentsModally()` is up.
    @Entry var isModalPresented: Bool?
}

// MARK: - View modifiers

extension View {
    /// Marks a text field, so the editor's arrow-key menu items are off while it has focus.
    func editsText() -> some View {
        focusedValue(\.isEditingText, true)
    }

    /// Marks the content of a sheet, so the editor's arrow-key menu items are off while it is up.
    func presentsModally() -> some View {
        focusedSceneValue(\.isModalPresented, true)
    }
}
