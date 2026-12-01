import Foundation
import Testing

@testable import MacselectUI

@MainActor
@Suite("EditorModel+Panes: active pane")
struct EditorModelPaneTests {
    @Test func sourceIsActiveAtFirstAndTabSwitchesBackAndForth() {
        let editor = EditorModel(sourceLocation: URL(filePath: "/Users/test"))
        #expect(editor.isActivePane(.source))
        editor.switchActivePane()
        #expect(editor.activePane == .target)
        #expect(!editor.isActivePane(.source))
        editor.switchActivePane()
        #expect(editor.activePane == .source)
    }

    @Test func activatingAPaneMakesItActive() {
        let editor = EditorModel(sourceLocation: URL(filePath: "/Users/test"))
        editor.activatePane(.target)
        #expect(editor.activePane == .target)
        editor.activatePane(.target)
        #expect(editor.activePane == .target)
        editor.activatePane(.source)
        #expect(editor.activePane == .source)
    }
}
