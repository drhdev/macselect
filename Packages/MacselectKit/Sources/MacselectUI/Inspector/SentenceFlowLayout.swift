import SwiftUI

/// Lays out words and controls like text: left to right, wrapping into new lines, each line centered
/// vertically. Used for the rule sentence and for pattern suggestions.
struct SentenceFlowLayout: Layout {
    // Same values as `Spacing.extraSmall` and `Spacing.small`; `Layout` is not main-actor isolated.
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        arrangement(maxWidth: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let result = arrangement(maxWidth: bounds.width, subviews: subviews)
        for (subview, origin) in zip(subviews, result.origins) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrangement(maxWidth: CGFloat, subviews: Subviews) -> (origins: [CGPoint], size: CGSize) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var lines: [[Int]] = [[]]
        var lineWidth: CGFloat = 0
        for (index, size) in sizes.enumerated() {
            let needed = lines[lines.count - 1].isEmpty ? size.width : lineWidth + spacing + size.width
            if needed > maxWidth, !lines[lines.count - 1].isEmpty {
                lines.append([index])
                lineWidth = size.width
            } else {
                lines[lines.count - 1].append(index)
                lineWidth = needed
            }
        }
        var origins = Array(repeating: CGPoint.zero, count: sizes.count)
        var y: CGFloat = 0
        var width: CGFloat = 0
        for line in lines where !line.isEmpty {
            let height = line.map { sizes[$0].height }.max() ?? 0
            var x: CGFloat = 0
            for index in line {
                origins[index] = CGPoint(x: x, y: y + (height - sizes[index].height) / 2)
                x += sizes[index].width + spacing
            }
            width = max(width, x - spacing)
            y += height + lineSpacing
        }
        return (origins, CGSize(width: width, height: max(0, y - lineSpacing)))
    }
}

#Preview {
    SentenceFlowLayout {
        ForEach(
            ["Back up", "the newest", "1", "file(s)", "in", "Enpass Exports", "whose name ends with", ".json"],
            id: \.self
        ) { word in
            Text(verbatim: word)
                .padding(4)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
        }
    }
    .frame(width: 240)
    .padding()
}
