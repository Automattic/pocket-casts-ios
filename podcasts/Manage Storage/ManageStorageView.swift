import SwiftUI
import PocketCastsUtils

struct ManageStorageView: View {
    @EnvironmentObject private var theme: Theme
    @ObservedObject var model: ManageStorageViewModel

    @State private var highlightedCategory: StorageCategory?
    @State private var categoryToClear: StorageCategory?

    var body: some View {
        List {
            Section {
                summary
                    .listRowBackground(theme.primaryUi02)
            } footer: {
                if let available = model.usage?.availableCapacity {
                    Text(L10n.manageStorageAvailable(format(available), UIDevice.current.localizedModel))
                        .foregroundStyle(theme.primaryText02)
                }
            }

            if let usage = model.usage {
                Section {
                    ForEach(usage.listedCategories) { category in
                        row(for: category, size: usage.size(of: category))
                            .listRowBackground(rowBackground(for: category))
                            .listRowSeparatorTint(theme.primaryUi05)
                    }
                } footer: {
                    Text(L10n.manageStorageFooter)
                        .foregroundStyle(theme.primaryText02)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.primaryUi04)
        .navigationTitle(L10n.manageStorageTitle)
        .applyDefaultThemeOptions()
        .onAppear {
            model.reload()
        }
    }

    // MARK: - Summary

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                if let highlightedCategory {
                    Circle()
                        .fill(color(for: highlightedCategory))
                        .frame(width: 10, height: 10)
                }
                Text(highlightedCategory?.title ?? L10n.manageStorageTotal)
                    .font(.headline)
                    .foregroundStyle(theme.primaryText01)
                Spacer()
                if let usage = model.usage {
                    Text(format(highlightedCategory.map { usage.size(of: $0) } ?? usage.total))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(theme.primaryText02)
                        .contentTransition(.numericText())
                } else {
                    ProgressView()
                }
            }

            StorageUsageBar(
                segments: segments,
                highlightedCategory: $highlightedCategory,
                emptyColor: theme.primaryUi05
            )

            if !segments.isEmpty {
                StorageLegendLayout(spacing: 12, lineSpacing: 6) {
                    ForEach(segments) { segment in
                        HStack(spacing: 4) {
                            Circle()
                                .fill(segment.color)
                                .frame(width: 8, height: 8)
                            Text(segment.category.title)
                                .font(.caption)
                                .foregroundStyle(theme.primaryText02)
                        }
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 8)
        .animation(.snappy(duration: 0.2), value: highlightedCategory)
    }

    private var segments: [StorageUsageBar.Segment] {
        guard let usage = model.usage else { return [] }
        return usage.categoriesBySize.map {
            StorageUsageBar.Segment(category: $0, size: usage.size(of: $0), color: color(for: $0))
        }
    }

    // MARK: - Rows

    @ViewBuilder
    private func row(for category: StorageCategory, size: Int64) -> some View {
        switch category.action {
        case .manage:
            Button {
                model.manage(category)
            } label: {
                rowContent(for: category, size: size)
            }
            .buttonStyle(.plain)
            .accessibilityHint(L10n.manageStorageManageHint)
        case .clear:
            Button {
                guard model.clearingCategory == nil else { return }
                categoryToClear = category
            } label: {
                rowContent(for: category, size: size)
            }
            .buttonStyle(.plain)
            .accessibilityHint(L10n.manageStorageClearHint)
            .confirmationDialog(
                L10n.manageStorageClearTitle(category.title),
                isPresented: Binding(
                    get: { categoryToClear == category },
                    set: { if !$0 { categoryToClear = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button(L10n.clear, role: .destructive) {
                    model.clear(category)
                }
                Button(L10n.cancel, role: .cancel) {}
            } message: {
                Text(clearMessage(for: category))
            }
        case .none:
            rowContent(for: category, size: size)
                .accessibilityElement(children: .combine)
        }
    }

    private func rowContent(for category: StorageCategory, size: Int64) -> some View {
        HStack(spacing: 12) {
            Image(systemName: category.systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(color(for: category), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(category.title)
                    .foregroundStyle(theme.primaryText01)
                Text(category.subtitle)
                    .font(.footnote)
                    .foregroundStyle(theme.primaryText02)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(format(size))
                .monospacedDigit()
                .foregroundStyle(theme.primaryText02)
                .fixedSize()

            accessory(for: category)
                .fixedSize()
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func accessory(for category: StorageCategory) -> some View {
        switch category.action {
        case .manage:
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.primaryIcon02)
                .accessibilityHidden(true)
        case .clear:
            if model.clearingCategory == category {
                ProgressView()
            } else {
                Text(L10n.clear)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.primaryInteractive01)
            }
        case .none:
            EmptyView()
        }
    }

    // MARK: - Helpers

    private func rowBackground(for category: StorageCategory) -> some View {
        ZStack {
            theme.primaryUi02
            if highlightedCategory == category {
                color(for: category).opacity(0.15)
            }
        }
    }

    private func color(for category: StorageCategory) -> Color {
        switch category {
        case .downloads: theme.filter05
        case .files: theme.filter06
        case .streamingCache: theme.filter02
        case .artwork: theme.filter03
        case .cachedContent: theme.filter04
        case .database: theme.filter07
        case .other: theme.primaryIcon02
        }
    }

    private func format(_ bytes: Int64) -> String {
        SizeFormatter.shared.noDecimalFormat(bytes: bytes)
    }

    private func clearMessage(for category: StorageCategory) -> String {
        switch category {
        case .streamingCache: L10n.manageStorageClearStreamingCacheMessage
        case .artwork: L10n.manageStorageClearArtworkMessage
        case .cachedContent: L10n.manageStorageClearCachedContentMessage
        case .downloads, .files, .database, .other: ""
        }
    }
}

// MARK: - UIKit

extension ManageStorageView {
    /// Makes the screen, pushing the screens that manage downloads and files onto its navigation controller.
    @MainActor
    static func makeViewController() -> UIViewController {
        let model = ManageStorageViewModel()
        let controller = ThemedHostingController(rootView: ManageStorageView(model: model))
        controller.title = L10n.manageStorageTitle
        model.onManage = { [weak controller] category in
            let destination: UIViewController
            switch category {
            case .downloads:
                destination = DownloadedFilesViewController()
            case .files:
                destination = UploadedViewController()
            case .streamingCache, .artwork, .cachedContent, .database, .other:
                return
            }
            controller?.navigationController?.pushViewController(destination, animated: true)
        }
        return controller
    }
}

// MARK: - Legend

/// Lays out the legend items in rows, wrapping to a new row when one is full.
private struct StorageLegendLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews: subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let proposedWidth = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if proposedWidth > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty {
            rows.append(current)
        }
        return rows
    }
}
