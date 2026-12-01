import MacselectPorts
import SwiftUI

/// Four-segment strength meter with text, so the strength is never conveyed by color alone.
struct PasswordStrengthMeter: View {
    let strength: PasswordStrength?

    var body: some View {
        HStack(spacing: Spacing.small) {
            HStack(spacing: Spacing.extraSmall) {
                ForEach(PasswordStrength.allCases, id: \.self) { level in
                    Capsule()
                        .fill(isFilled(level) ? tint : Color.secondary.opacity(0.25))
                        .frame(height: 4)
                }
            }
            .frame(maxWidth: 160)
            .accessibilityHidden(true)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Password strength", bundle: .module))
        .accessibilityValue(Text(label))
    }

    private func isFilled(_ level: PasswordStrength) -> Bool {
        guard let strength else { return false }
        return level <= strength
    }

    private var tint: Color {
        switch strength {
        case .weak, nil: .red
        case .fair: .orange
        case .good: .yellow
        case .strong: .green
        }
    }

    private var label: LocalizedStringResource {
        switch strength {
        case nil: LocalizedStringResource("No password", bundle: .macselectUI)
        case .weak: LocalizedStringResource("Weak", bundle: .macselectUI)
        case .fair: LocalizedStringResource("Fair", bundle: .macselectUI)
        case .good: LocalizedStringResource("Good", bundle: .macselectUI)
        case .strong: LocalizedStringResource("Strong", bundle: .macselectUI)
        }
    }
}

#Preview {
    VStack(alignment: .leading) {
        PasswordStrengthMeter(strength: nil)
        ForEach(PasswordStrength.allCases, id: \.self) { PasswordStrengthMeter(strength: $0) }
    }
    .padding()
    .environment(\.services, .preview)
}
