import SwiftUI

/// Lays out subviews in rows that wrap to the proposed width, with each row centered.
struct CenteredFlowLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = makeRows(proposal: proposal, subviews: subviews)
        let contentWidth = rows.map(\.width).max() ?? 0
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: max(contentWidth, proposal.width ?? 0), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in makeRows(proposal: proposal, subviews: subviews) {
            for item in row.items {
                let point = CGPoint(
                    x: item.x + (bounds.width - row.width) / 2 + bounds.minX,
                    y: row.y + (row.height - item.size.height) / 2 + bounds.minY
                )
                subviews[item.index].place(at: point, anchor: .topLeading, proposal: proposal)
            }
        }
    }

    private struct Row {
        var items: [(index: Int, size: CGSize, x: CGFloat)] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func makeRows(proposal: ProposedViewSize, subviews: Subviews) -> [Row] {
        let maxWidth = proposal.width ?? .infinity
        var rows: [Row] = []
        var row = Row()
        var x: CGFloat = 0
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(proposal)
            var spacing = row.items.isEmpty ? 0 : horizontalSpacing
            if !row.items.isEmpty, x + size.width + spacing > maxWidth {
                row.width = x
                rows.append(row)
                row = Row()
                spacing = 0
                x = 0
            }
            row.items.append((index, size, x + spacing))
            row.height = max(row.height, size.height)
            x += size.width + spacing
        }
        if !row.items.isEmpty {
            row.width = x
            rows.append(row)
        }
        var y: CGFloat = 0
        for index in rows.indices {
            let spacing = index == 0 ? 0 : verticalSpacing
            rows[index].y = y + spacing
            y += rows[index].height + spacing
        }
        return rows
    }
}
