import SwiftUI

/// Placeholder header with the "Wohin", "Wann" and "Verlauf" chips; replaced by work package B6.
struct HeaderBar: View {
    var body: some View {
        HStack(spacing: Spacing.small) {
            Chip(LocalizedStringResource("Wohin", bundle: .macselectUI), symbolName: "externaldrive") {}
            Chip(LocalizedStringResource("Wann", bundle: .macselectUI), symbolName: "clock") {}
            Chip(LocalizedStringResource("Verlauf", bundle: .macselectUI), symbolName: "clock.arrow.circlepath") {}
            Spacer()
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
    }
}

#Preview {
    HeaderBar()
}
