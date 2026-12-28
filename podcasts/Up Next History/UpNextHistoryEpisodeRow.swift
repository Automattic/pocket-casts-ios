import SwiftUI
import PocketCastsDataModel

/// A read-only episode row that matches the design of the Up Next list
struct UpNextHistoryEpisodeRow: View {
    @EnvironmentObject private var theme: Theme

    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var scaledImageSize: CGFloat = 56
    @ScaledMetric(relativeTo: .largeTitle) private var scaledIconSize: CGFloat = 16

    let episode: BaseEpisode

    var body: some View {
        HStack(spacing: 12) {
            artwork
            details
        }
        .padding(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
        .overlay(alignment: .bottom) {
            theme.primaryUi05
                .frame(height: 1 / displayScale)
        }
        .accessibilityElement(children: .combine)
    }

    private var artwork: some View {
        let size = max(56, scaledImageSize)
        return EpisodeImage(episode: episode)
            .aspectRatio(contentMode: .fill)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
            .accessibilityLabel(episode.subTitle())
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(EpisodeDateHelper.formattedDate(for: episode))
                .font(size: 11, style: .caption2, weight: .semibold)
                .foregroundStyle(theme.primaryText02)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)

            HStack(spacing: 5) {
                Text(episode.displayableTitle())
                    .font(size: 15, style: .subheadline, weight: .medium)
                    .foregroundStyle(theme.primaryText01)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if episode.keepEpisode {
                    icon("list_starred", label: L10n.statusStarred)
                        .foregroundStyle(theme.support10)
                }
            }

            HStack(spacing: 8) {
                if episode.downloaded(pathFinder: DownloadManager.shared) {
                    icon("list_downloaded", label: L10n.statusDownloaded)
                }
                Text(episode.displayableInfo(includeSize: false))
                    .font(size: 13, style: .footnote)
                    .foregroundStyle(theme.primaryText02)
                    .lineLimit(1)
            }
        }
    }

    private func icon(_ name: String, label: String) -> some View {
        let size = max(16, scaledIconSize)
        return Image(name)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityLabel(label)
    }
}
