import SwiftUI

/// Symbol plus text for a status. The text can be hidden visually; VoiceOver always reads it.
public struct StatusBadge: View {
    private let level: StatusLevel
    private let text: LocalizedStringResource
    private let showsText: Bool

    public init(_ level: StatusLevel, text: LocalizedStringResource? = nil, showsText: Bool = true) {
        self.level = level
        self.text = text ?? level.label
        self.showsText = showsText
    }

    public var body: some View {
        Label {
            if showsText { Text(text) }
        } icon: {
            Image(systemName: level.symbolName)
                .foregroundStyle(level.tint)
        }
        .labelStyle(.titleAndIcon)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(text))
    }
}

#Preview {
    VStack(alignment: .leading) {
        ForEach(StatusLevel.allCases, id: \.self) { StatusBadge($0) }
    }
    .padding()
}
