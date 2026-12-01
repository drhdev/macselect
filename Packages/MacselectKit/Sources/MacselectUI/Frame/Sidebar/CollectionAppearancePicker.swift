import MacselectModel
import MacselectTestSupport
import SwiftUI

/// Popover for a collection's symbol and color, like the list info of Reminders: a row of colors and a grid of
/// symbols. Every pick is applied at once through `AppModel` (saved, undoable with ⌘Z); there is no "Done".
struct CollectionAppearancePicker: View {
    let collection: BackupCollection
    /// The main window's undo manager, passed in by the window: the popover's own environment would give the
    /// popover window's manager, a separate stack from the editor's.
    let undoManager: UndoManager?

    @Environment(AppModel.self) private var appModel
    @Environment(EditorModel.self) private var editor

    private let columns = Array(repeating: GridItem(.fixed(32), spacing: Spacing.small), count: 6)

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(spacing: Spacing.small) {
                CollectionIcon(current)
                    .font(.title2)
                Text(current.name)
                    .font(.headline)
                    .lineLimit(1)
            }

            Text("Color", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: Spacing.small) {
                ForEach(CollectionColor.allCases, id: \.self) { color in
                    colorButton(color)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Color", bundle: .module))

            Text("Symbol", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.small) {
                ForEach(CollectionAppearanceChoices.symbols(including: current.symbol)) { symbol in
                    symbolButton(symbol)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Symbol", bundle: .module))
        }
        .padding(Spacing.large)
        .frame(width: 260, alignment: .leading)
    }

    /// The newest state, so the popover follows its own picks and undo.
    private var current: BackupCollection {
        appModel.collections.first { $0.id == collection.id } ?? collection
    }

    // MARK: Choices

    private func colorButton(_ color: CollectionColor) -> some View {
        let isSelected = current.color == color
        return Button {
            appModel.setColor(color, of: collection.id, undoManager: undoManager, editor: editor)
        } label: {
            Circle()
                .fill(color.color)
                .frame(width: 20, height: 20)
                .overlay {
                    if isSelected {
                        Circle()
                            .strokeBorder(.primary, lineWidth: 2)
                            .padding(-4)
                    }
                }
                .frame(width: 26, height: 26)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(CollectionAppearanceChoices.title(of: color)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(Text(CollectionAppearanceChoices.title(of: color)))
    }

    private func symbolButton(_ symbol: CollectionAppearanceChoices.Symbol) -> some View {
        let isSelected = current.symbol == symbol.name
        return Button {
            appModel.setSymbol(symbol.name, of: collection.id, undoManager: undoManager, editor: editor)
        } label: {
            Image(systemName: symbol.name)
                .font(.body)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(current.color.color))
                .frame(width: 32, height: 32)
                .background {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(isSelected ? AnyShapeStyle(current.color.color) : AnyShapeStyle(.quaternary))
                }
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(symbol.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(Text(symbol.title))
    }
}

#Preview {
    CollectionAppearancePicker(collection: SampleCollections.enpass, undoManager: nil)
        .environment(AppModel.preview)
        .environment(EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome))
}

#Preview("Dark") {
    CollectionAppearancePicker(collection: SampleCollections.dotfiles, undoManager: nil)
        .environment(AppModel.preview)
        .environment(EditorModel(sourceLocation: ServiceContainer.preview.paths.userHome))
        .preferredColorScheme(.dark)
}
