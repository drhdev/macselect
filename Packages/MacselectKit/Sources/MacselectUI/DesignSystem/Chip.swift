import SwiftUI

/// A compact button with symbol, title and current value, e.g. the header chips "Wohin", "Wann", "Verlauf".
public struct Chip: View {
    private let title: LocalizedStringResource
    private let value: String?
    private let symbolName: String
    private let action: () -> Void

    public init(
        _ title: LocalizedStringResource, value: String? = nil, symbolName: String, action: @escaping () -> Void
    ) {
        self.title = title
        self.value = value
        self.symbolName = symbolName
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.extraSmall) {
                Image(systemName: symbolName)
                    .accessibilityHidden(true)
                Text(title)
                    .fontWeight(.medium)
                if let value {
                    Text(value)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityLabel(Text(title))
        .accessibilityValue(value.map { Text($0) } ?? Text(verbatim: ""))
    }
}

#Preview {
    HStack {
        Chip(LocalizedStringResource("Wohin", bundle: .macselectUI), value: "~/Backups", symbolName: "externaldrive") {}
        Chip(LocalizedStringResource("Wann", bundle: .macselectUI), value: "täglich 20:00", symbolName: "clock") {}
    }
    .padding()
}
