import Foundation
import Testing

@testable import MacselectUI

@MainActor
@Suite("Arrow shortcuts while editing text")
struct TextEditingShortcutGateTests {
    private func blocked(
        editingText: Bool = false, modal: Bool = false, header: HeaderModel? = HeaderModel(),
        editor: EditorModel? = EditorModel(sourceLocation: URL(filePath: "/Users/test"))
    ) -> Bool {
        TextEditingShortcutGate.blocksArrowShortcuts(
            isEditingText: editingText, isModalPresented: modal, header: header, editor: editor)
    }

    @Test func shortcutsWorkWithoutTextFocusOrSheet() {
        #expect(!blocked())
        #expect(!blocked(header: nil, editor: nil))
    }

    @Test func aFocusedTextFieldOrSheetBlocksThem() {
        #expect(blocked(editingText: true))
        #expect(blocked(modal: true))
    }

    @Test func headerSheetsAndPopoversBlockThem() {
        let presenters: [(HeaderModel) -> Void] = [
            { $0.isOptionsPresented = true }, { $0.isWherePresented = true }, { $0.isWhenPresented = true },
            { $0.isHistoryPresented = true },
        ]
        for present in presenters {
            let header = HeaderModel()
            present(header)
            #expect(blocked(header: header))
        }
    }

    @Test func goToFolderSheetBlocksThem() {
        let editor = EditorModel(sourceLocation: URL(filePath: "/Users/test"))
        editor.isGoToFolderPresented = true
        #expect(blocked(editor: editor))
    }
}
