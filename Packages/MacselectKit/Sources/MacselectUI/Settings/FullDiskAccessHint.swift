import SwiftUI

/// Explains Full Disk Access and links directly to the matching pane in System Settings.
/// Used by the settings and at the end of the setup assistant when an entry needs it.
struct FullDiskAccessHint: View {
    /// Shows "Check Again", which calls `checkAgain`.
    let showsCheckAgain: Bool
    var checkAgain: () -> Void = {}
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Label {
                Text("Full Disk Access needed", bundle: .module)
                    .font(.headline)
            } icon: {
                Image(systemName: StatusLevel.warning.symbolName)
                    .foregroundStyle(StatusLevel.warning.tint)
            }
            Text(
                "Some files you selected are protected by macOS, for example in Mail, Safari or Messages. To back them up, allow macselect under Privacy & Security → Full Disk Access.",
                bundle: .module
            )
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button {
                    if let url = SystemSettingsPane.fullDiskAccess.url { openURL(url) }
                } label: {
                    Text("Open System Settings", bundle: .module)
                }
                .accessibilityHint(Text("Opens Privacy & Security, Full Disk Access.", bundle: .module))
                if showsCheckAgain {
                    Button(action: checkAgain) {
                        Text("Check Again", bundle: .module)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    FullDiskAccessHint(showsCheckAgain: true)
        .padding()
        .frame(width: 460)
        .environment(\.services, .preview)
}
