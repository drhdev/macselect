import MacselectModel
import MacselectPorts
import SwiftUI

/// Name cell of a source entry: symbol, name, markers ● (in the collection), 🔒 (needs root) and the
/// filter highlight. Every state has a symbol and a VoiceOver text, never color alone.
struct SourceItemLabel: View {
    let item: FileItem
    let mark: SourceMarks.Mark
    let isFilterMatch: Bool
    let isLinked: Bool

    var body: some View {
        HStack(spacing: Spacing.extraSmall) {
            Image(systemName: symbolName)
                .foregroundStyle(item.isDirectory && !item.isPackage ? Color.accentColor : .secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(item.name)
                .lineLimit(1)
                .truncationMode(.middle)
                .fontWeight(isFilterMatch ? .semibold : nil)
                .foregroundStyle(item.isHidden ? .secondary : .primary)
            if isFilterMatch {
                Image(systemName: "line.3.horizontal.decrease.circle.fill")
                    .foregroundStyle(.tint)
                    .help(Text("Matches the filter", bundle: .module))
                    .accessibilityHidden(true)
            }
            if isLinked {
                Image(systemName: "link")
                    .foregroundStyle(.tint)
                    .help(Text("Selected in the image contents", bundle: .module))
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            accessMarker
            collectionMarker
        }
        .padding(.horizontal, Spacing.extraSmall)
        .background {
            if isFilterMatch || isLinked {
                RoundedRectangle(cornerRadius: 4).fill(.tint.opacity(0.15))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(item.name))
        .accessibilityValue(accessibilityValue)
    }

    private var symbolName: String {
        if item.isSymbolicLink { return "arrowshape.turn.up.right" }
        if item.isPackage { return "shippingbox" }
        return item.isDirectory ? "folder.fill" : "doc"
    }

    @ViewBuilder private var collectionMarker: some View {
        switch mark {
        case .included:
            Image(systemName: "circle.fill")
                .font(.caption2)
                .foregroundStyle(.tint)
                .help(Text("In this collection", bundle: .module))
        case .containsIncluded:
            Image(systemName: "circle.fill")
                .font(.system(size: 5))
                .foregroundStyle(.secondary)
                .help(Text("Contains entries of this collection", bundle: .module))
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder private var accessMarker: some View {
        if let access = accessDescription {
            Image(systemName: access.symbol)
                .foregroundStyle(.secondary)
                .help(Text(access.text))
        }
    }

    private var accessDescription: (symbol: String, text: LocalizedStringResource)? {
        switch item.access {
        case .readable:
            nil
        case .needsRoot:
            ("lock.fill", LocalizedStringResource("Needs administrator rights", bundle: .macselectUI))
        case .needsFullDiskAccess:
            ("lock.shield", LocalizedStringResource("Full Disk Access required", bundle: .macselectUI))
        case .noAccess:
            ("hand.raised.fill", LocalizedStringResource("No access", bundle: .macselectUI))
        case .systemProtected:
            (
                "lock.trianglebadge.exclamationmark",
                LocalizedStringResource("Protected by the system", bundle: .macselectUI)
            )
        }
    }

    private var accessibilityValue: Text {
        var parts: [Text] = [
            item.isDirectory && !item.isPackage
                ? Text("Folder", bundle: .module) : Text("File", bundle: .module)
        ]
        switch mark {
        case .included: parts.append(Text("In this collection", bundle: .module))
        case .containsIncluded: parts.append(Text("Contains entries of this collection", bundle: .module))
        case .none: break
        }
        if let access = accessDescription { parts.append(Text(access.text)) }
        if isFilterMatch { parts.append(Text("Matches the filter", bundle: .module)) }
        if isLinked { parts.append(Text("Selected in the image contents", bundle: .module)) }
        return parts.dropFirst().reduce(parts[0]) { Text("\($0), \($1)", bundle: .module) }
    }
}

#Preview {
    let home = ServiceContainer.preview.paths.userHome
    VStack(alignment: .leading) {
        SourceItemLabel(
            item: FileItem(url: home.appending(path: ".ssh"), name: ".ssh", isDirectory: true, isHidden: true, size: 0),
            mark: .included, isFilterMatch: false, isLinked: false)
        SourceItemLabel(
            item: FileItem(url: home.appending(path: "Enpass.json"), name: "Enpass.json", isDirectory: false, size: 10),
            mark: .none, isFilterMatch: true, isLinked: false)
        SourceItemLabel(
            item: FileItem(
                url: URL(filePath: "/etc/hosts"), name: "hosts", isDirectory: false, size: 10, access: .needsRoot),
            mark: .containsIncluded, isFilterMatch: false, isLinked: true)
    }
    .environment(\.services, .preview)
    .frame(width: 280)
    .padding()
}
