import SwiftUI

/// Secondary line under a target entry that names where it comes from, e.g. "from ~/Documents/Enpass".
public struct OriginLine: View {
    private let path: String

    /// - Parameter path: Display path, already abbreviated with `~`.
    public init(path: String) {
        self.path = path
    }

    public var body: some View {
        Label {
            Text("from \(path)", bundle: .module)
                .lineLimit(1)
                .truncationMode(.middle)
        } icon: {
            Image(systemName: "arrow.turn.down.right")
                .accessibilityHidden(true)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

#Preview {
    OriginLine(path: "~/Documents/Enpass/Backups")
        .padding()
}
