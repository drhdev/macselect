import SwiftUI

/// Header of the target pane, "Contents of the Image", tinted while the pane is active like the source
/// toolbar (concept §6.0, D3). Clicking it activates the pane.
struct TargetPaneHeader: View {
    var body: some View {
        HStack(spacing: Spacing.small) {
            Label {
                Text("Contents of the Image", bundle: .module)
            } icon: {
                Image(systemName: "opticaldisc")
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.small)
        .frame(minHeight: 28)
        .paneHeader(.target)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview("Active") {
    let editor = EditorModel.targetPreview()
    editor.activePane = .target
    return TargetPaneHeader()
        .targetPreviewEnvironment(editor)
        .frame(width: 360)
}

#Preview("Inactive, dark") {
    TargetPaneHeader()
        .targetPreviewEnvironment(.targetPreview())
        .frame(width: 360)
        .preferredColorScheme(.dark)
}
