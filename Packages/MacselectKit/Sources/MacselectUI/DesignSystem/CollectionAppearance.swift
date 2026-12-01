import MacselectModel
import MacselectTestSupport
import SwiftUI

extension CollectionColor {
    /// System color for the collection; adapts to light and dark mode.
    public var color: Color {
        switch self {
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .teal: .teal
        case .gray: .gray
        }
    }
}

/// The symbol of a collection in its color, as used in sidebar, menu bar and header.
public struct CollectionIcon: View {
    private let collection: BackupCollection

    public init(_ collection: BackupCollection) {
        self.collection = collection
    }

    public var body: some View {
        Image(systemName: collection.symbol)
            .foregroundStyle(collection.color.color)
            .accessibilityHidden(true)
    }
}

#Preview {
    HStack {
        ForEach(SampleCollections.all) { CollectionIcon($0) }
    }
    .padding()
}
