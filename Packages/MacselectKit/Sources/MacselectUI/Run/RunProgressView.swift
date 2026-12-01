import SwiftUI

/// Placeholder for the run progress with phases and cancel button; replaced by work package B6.
struct RunProgressView: View {
    let runState: RunState

    var body: some View {
        if let progress = runState.progress {
            ProgressView(value: progress.fractionCompleted)
                .accessibilityLabel(Text("Backup in progress", bundle: .module))
        }
    }
}
