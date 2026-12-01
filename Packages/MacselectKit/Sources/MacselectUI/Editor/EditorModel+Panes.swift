import Foundation

/// The active pane of the editor (work package D3, concept §6.0): its header is tinted, `Tab` switches to
/// the other pane and clicking a pane activates it.
extension EditorModel {
    /// Makes `pane` the active one; does nothing when it already is, so observers are not woken.
    func activatePane(_ pane: Pane) {
        guard activePane != pane else { return }
        activePane = pane
    }

    /// Switches between source and target (`Tab`).
    func switchActivePane() {
        activePane = activePane == .source ? .target : .source
    }

    /// Whether `pane` is the active one.
    func isActivePane(_ pane: Pane) -> Bool { activePane == pane }
}
