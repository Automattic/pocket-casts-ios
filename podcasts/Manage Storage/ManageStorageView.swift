import SwiftUI
import PocketCastsUtils

struct ManageStorageView: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.displayScale) private var displayScale
    @ObservedObject var model: ManageStorageViewModel

    @State private var highlightedCategory: StorageCategory?
    @State private var categoryToClear: StorageCategory?

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                summaryCard
                ForEach(StorageCategory.Group.allCases) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        card(for: group.categories)
                        if let footer = group.footer {
                            Text(footer)
                                .font(size: 13, style: .footnote)
                                .foregroundStyle(theme.primaryText02)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 16)
                        }
                    }
                }
                dataUseCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 32)
            .redacted(reason: model.usage == nil ? .placeholder : [])
        }
        .miniPlayerSafeAreaInset()
        .background(theme.primaryUi04)
        .navigationTitle(L10n.settingsStorage)
        .applyDefaultThemeOptions(backgroundOverride: .primaryUi04)
        .onAppear {
            model.didAppear()
        }
    }

    // MARK: - Summary

    private var summaryCard: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                hero
                StorageUsageBar(
                    segments: segments,
                    highlightedCategory: $highlightedCategory,
                    emptyColor: theme.primaryUi05
                )
            }
            .padding(16)
            .padding(.top, 4)

            separator

            HStack(alignment: .top, spacing: 0) {
                summaryValue(format(model.usage?.clearableSize ?? 0), label: L10n.manageStorageClearable)
                summaryValue(format(model.usage?.availableCapacity ?? 0), label: L10n.manageStorageAvailableSpace)
                summaryValue(
                    downloadedEpisodeCount.formatted(),
                    label: downloadedEpisodeCount == 1 ? L10n.manageStorageDownloadsCountSingular : L10n.manageStorageDownloadsCountPlural
                )
            }
            .padding(.vertical, 16)
        }
        .background(theme.primaryUi01, in: cardShape)
        .animation(.snappy(duration: 0.2), value: highlightedCategory)
    }

    private var hero: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(format(highlightedCategory.map(size(of:)) ?? model.usage?.total ?? 0))
                .font(size: 40, style: .largeTitle, weight: .bold)
                .monospacedDigit()
                .foregroundStyle(theme.primaryText01)
                .contentTransition(.numericText())
                .lineLimit(1)
                .fixedSize()

            if let highlightedCategory {
                Circle()
                    .fill(color(for: highlightedCategory))
                    .frame(width: 10, height: 10)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            }

            Text(highlightedCategory?.title ?? L10n.manageStorageUsed)
                .font(size: 20, style: .title3, weight: .semibold)
                .foregroundStyle(theme.primaryText02)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func summaryValue(_ value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(size: 18, style: .headline, weight: .bold)
                .monospacedDigit()
                .foregroundStyle(theme.primaryText01)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(size: 11, style: .caption2, weight: .semibold)
                .textCase(.uppercase)
                .tracking(0.3)
                .foregroundStyle(theme.primaryText02)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    private var downloadedEpisodeCount: Int {
        model.usage?.downloadedEpisodeCount ?? 0
    }

    /// The bar's segments, in the same order as the rows below it.
    private var segments: [StorageUsageBar.Segment] {
        guard let usage = model.usage else { return [] }
        return StorageCategory.Group.allCases
            .flatMap(\.categories)
            .filter { usage.size(of: $0) > 0 }
            .map { StorageUsageBar.Segment(category: $0, size: usage.size(of: $0), color: color(for: $0)) }
    }

    // MARK: - Cards

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
    }

    private var separator: some View {
        Rectangle()
            .fill(theme.primaryUi05)
            .frame(height: 1 / displayScale)
    }

    private func card(for categories: [StorageCategory]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(categories.enumerated()), id: \.element) { index, category in
                if index > 0 {
                    separator
                        .padding(.leading, 56)
                }
                row(for: category)
            }
        }
        .background(theme.primaryUi01)
        .clipShape(cardShape)
    }

    // MARK: - Data Use

    private var dataUseCard: some View {
        Toggle(isOn: $model.warnBeforeUsingData) {
            HStack(spacing: 16) {
                Image("settings_wifi")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(theme.primaryIcon01)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.settingsStorageDataWarning)
                        .font(size: 15, style: .subheadline)
                        .foregroundStyle(theme.primaryText01)
                    Text(L10n.manageStorageDataWarningDescription)
                        .font(size: 13, style: .footnote)
                        .foregroundStyle(theme.primaryText02)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(theme.primaryInteractive01)
        .padding(.leading, 16)
        .padding(.trailing, 18)
        .padding(.vertical, 12)
        .frame(minHeight: 60)
        .background(theme.primaryUi01, in: cardShape)
    }

    // MARK: - Rows

    @ViewBuilder
    private func row(for category: StorageCategory) -> some View {
        Group {
            switch category.action {
            case .manage:
                Button {
                    model.manage(category)
                } label: {
                    rowContent(for: category) {
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.primaryIcon02)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(StorageRowButtonStyle(highlight: theme.primaryUi01Active))
                .accessibilityHint(L10n.manageStorageManageHint)
            case .clear:
                rowContent(for: category) {
                    clearButton(for: category)
                }
            case .none:
                rowContent(for: category) {
                    EmptyView()
                }
            }
        }
        .opacity(highlightedCategory == nil || highlightedCategory == category ? 1 : 0.35)
    }

    /// A row with the category's icon, and its name over its size.
    private func rowContent<Accessory: View>(for category: StorageCategory, @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 16) {
            icon(for: category)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .foregroundStyle(category.action == .none ? theme.primaryIcon02 : theme.primaryIcon01)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(category.title)
                    .font(size: 15, style: .subheadline)
                    .foregroundStyle(theme.primaryText01)
                sizeLabel(for: category)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            accessory()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }

    private func sizeLabel(for category: StorageCategory) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color(for: category))
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(format(size(of: category)))
                .font(size: 13, style: .footnote)
                .monospacedDigit()
                .foregroundStyle(theme.primaryText02)
        }
    }

    private func clearButton(for category: StorageCategory) -> some View {
        Button {
            categoryToClear = category
        } label: {
            ZStack {
                Text(L10n.clear)
                    .opacity(model.clearingCategory == category ? 0 : 1)
                if model.clearingCategory == category {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .font(size: 15, style: .subheadline, weight: .semibold)
            .foregroundStyle(theme.primaryInteractive01)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(theme.primaryUi02Selected, in: Capsule())
            .fixedSize()
        }
        .buttonStyle(.plain)
        .disabled(size(of: category) == 0 || model.clearingCategory != nil)
        .opacity(size(of: category) == 0 ? 0.4 : 1)
        .accessibilityLabel(L10n.manageStorageClearAction(category.title))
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
    }

    // MARK: - Helpers

    private func size(of category: StorageCategory) -> Int64 {
        model.usage?.size(of: category) ?? 0
    }

    private func icon(for category: StorageCategory) -> Image {
        switch category {
        case .downloads: Image("profile-download")
        case .files: Image("profile_files")
        case .streamingCache: Image("filter_headphones")
        case .artwork: Image("podcastlist_smallgrid")
        case .cachedContent: Image("show_notes")
        case .app: Image("settings_about")
        case .database: Image("settings_storage")
        case .other: Image("more")
        }
    }

    private func color(for category: StorageCategory) -> Color {
        switch category {
        case .downloads: theme.filter05
        case .files: theme.filter06
        case .streamingCache: theme.filter02
        case .artwork: theme.filter03
        case .cachedContent: theme.filter04
        case .app: theme.filter01
        case .database: theme.filter07
        case .other: theme.primaryIcon02
        }
    }

    private func format(_ bytes: Int64) -> String {
        SizeFormatter.shared.defaultFormat(bytes: bytes)
    }

    private func clearMessage(for category: StorageCategory) -> String {
        switch category {
        case .streamingCache: L10n.manageStorageClearStreamingCacheMessage
        case .artwork: L10n.manageStorageClearArtworkMessage
        case .cachedContent: L10n.manageStorageClearCachedContentMessage
        case .downloads, .files, .app, .database, .other: ""
        }
    }
}

/// Highlights a row while it's pressed, like a table row.
private struct StorageRowButtonStyle: ButtonStyle {
    let highlight: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? highlight : .clear)
    }
}

// MARK: - UIKit

extension ManageStorageView {
    /// Makes the screen, pushing the screens that manage downloads and files onto its navigation controller.
    @MainActor
    static func makeViewController() -> UIViewController {
        let model = ManageStorageViewModel()
        let controller = ThemedHostingController(rootView: ManageStorageView(model: model))
        controller.title = L10n.settingsStorage
        model.onManage = { [weak controller] category in
            let destination: UIViewController
            switch category {
            case .downloads:
                destination = DownloadedFilesViewController()
            case .files:
                destination = UploadedViewController()
            case .streamingCache, .artwork, .cachedContent, .app, .database, .other:
                return
            }
            controller?.navigationController?.pushViewController(destination, animated: true)
        }
        model.onFirstAppear = { [weak controller] in
            guard let controller else { return }
            ManageDownloadsCoordinator.showModalIfNeeded(from: controller, source: "storage_and_data_usage")
        }
        return controller
    }
}
