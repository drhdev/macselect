import SwiftUI

/// Placeholder header with the "Where", "When" and "History" chips; replaced by work package B6.
struct HeaderBar: View {
    var body: some View {
        HStack(spacing: Spacing.small) {
            Chip(LocalizedStringResource("Where", bundle: .macselectUI), symbolName: "externaldrive") {}
            Chip(LocalizedStringResource("When", bundle: .macselectUI), symbolName: "clock") {}
            Chip(LocalizedStringResource("History", bundle: .macselectUI), symbolName: "clock.arrow.circlepath") {}
            Spacer()
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
    }
}

#Preview {
    HeaderBar()
}
