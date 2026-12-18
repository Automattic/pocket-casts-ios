import SwiftUI
import PocketCastsUtils

/// A horizontal bar split into one segment per storage category, sized by how much space each one takes up.
/// Dragging a finger across the bar highlights the segment under it.
struct StorageUsageBar: View {
    struct Segment: Identifiable, Equatable {
        let category: StorageCategory
        let size: Int64
        let color: Color

        var id: StorageCategory { category }
    }

    let segments: [Segment]
    @Binding var highlightedCategory: StorageCategory?
    let emptyColor: Color

    @State private var segmentFrames: [StorageCategory: CGRect] = [:]

    private static let height: CGFloat = 24
    private static let separatorWidth: CGFloat = 2
    private static let coordinateSpace = "StorageUsageBar"

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: Self.separatorWidth) {
                ForEach(segments) { segment in
                    Rectangle()
                        .fill(segment.color)
                        .opacity(highlightedCategory == nil || highlightedCategory == segment.category ? 1 : 0.3)
                        .frame(width: width(of: segment, in: proxy.size.width))
                        .background {
                            GeometryReader { segmentProxy in
                                Color.clear.preference(
                                    key: SegmentFramesKey.self,
                                    value: [segment.category: segmentProxy.frame(in: .named(Self.coordinateSpace))]
                                )
                            }
                        }
                }
            }
            .frame(width: proxy.size.width, alignment: .leading)
        }
        .frame(height: Self.height)
        .background(segments.isEmpty ? emptyColor : .clear)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .coordinateSpace(name: Self.coordinateSpace)
        .onPreferenceChange(SegmentFramesKey.self) { segmentFrames = $0 }
        .contentShape(Rectangle())
        .gesture(scrubGesture)
        .sensoryFeedback(.selection, trigger: highlightedCategory) { _, newValue in
            newValue != nil
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.manageStorageBarLabel)
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        segments
            .map { segment -> String in
                let size = SizeFormatter.shared.noDecimalFormat(bytes: segment.size)
                return "\(segment.category.title), \(size)"
            }
            .joined(separator: "; ")
    }

    /// The segments share the width left after the separators. Every segment keeps a sliver of width so that
    /// small categories stay visible and can be reached by dragging.
    private func width(of segment: Segment, in totalWidth: CGFloat) -> CGFloat {
        let total = segments.reduce(0) { $0 + $1.size }
        guard total > 0 else { return 0 }
        let available = totalWidth - Self.separatorWidth * CGFloat(max(0, segments.count - 1))
        let minimumWidth: CGFloat = 6
        let flexibleWidth = available - minimumWidth * CGFloat(segments.count)
        guard flexibleWidth > 0 else { return max(0, available / CGFloat(segments.count)) }
        return minimumWidth + flexibleWidth * CGFloat(segment.size) / CGFloat(total)
    }

    private var scrubGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.coordinateSpace))
            .onChanged { value in
                let category = category(at: value.location.x)
                if category != highlightedCategory {
                    highlightedCategory = category
                }
            }
            .onEnded { _ in
                highlightedCategory = nil
            }
    }

    /// The segment under `x`, or the nearest one when `x` falls on a separator or outside the bar.
    private func category(at x: CGFloat) -> StorageCategory? {
        segmentFrames.min { lhs, rhs in
            distance(from: x, to: lhs.value) < distance(from: x, to: rhs.value)
        }?.key
    }

    private func distance(from x: CGFloat, to frame: CGRect) -> CGFloat {
        if x < frame.minX { return frame.minX - x }
        if x > frame.maxX { return x - frame.maxX }
        return 0
    }
}

private struct SegmentFramesKey: PreferenceKey {
    static let defaultValue: [StorageCategory: CGRect] = [:]

    static func reduce(value: inout [StorageCategory: CGRect], nextValue: () -> [StorageCategory: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}
