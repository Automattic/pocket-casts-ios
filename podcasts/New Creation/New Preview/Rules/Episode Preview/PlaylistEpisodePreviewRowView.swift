import SwiftUI
import PocketCastsDataModel

struct PlaylistEpisodePreviewRowView: View {
    @EnvironmentObject var theme: Theme

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var scaledImageSize: CGFloat = 56
    @ScaledMetric(relativeTo: .largeTitle) private var scaledIconSize: CGFloat = 16

    let episode: BaseEpisode
    let hideSeparator: Bool

    var subtitle: String {
        let timeLeft = episode.displayableTimeLeft()
        if episode.wasDeleted {
            return "\(L10n.podcastUnavailable) • \(timeLeft)"
        } else if episode.archived {
            return "\(L10n.podcastArchived) • \(timeLeft)"
        }
        return timeLeft
    }

    var subtitleImage: String? {
        if episode.wasDeleted {
            return "option-cross-circle"
        } else if episode.archived {
            return "list_archived"
        }
        return nil
    }

    init(episode: BaseEpisode, hideSeparator: Bool = false) {
        self.episode = episode
        self.hideSeparator = hideSeparator
    }

    var body: some View {
        HStack(spacing: 12) {
            PlaylistEpisodeImageViewWrapper(
                episode: episode,
                size: .list
            )
            .frame(width: imageSize, height: imageSize)
            details
        }
        .opacity(episode.played() || episode.archived || episode.wasDeleted ? 0.5 : 1.0)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
        .overlay(alignment: .bottom) {
            if !hideSeparator {
                HairlineSeparator(color: theme.primaryUi05)
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(EpisodeDateHelper.formattedDate(for: episode))
                .font(size: 11, style: .caption2, weight: .semibold)
                .foregroundStyle(theme.primaryText02)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)

            HStack(spacing: 5) {
                Text(episode.title ?? "")
                    .font(size: 15, style: .subheadline, weight: .medium)
                    .foregroundStyle(theme.primaryText01)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if episode.keepEpisode {
                    icon(Image("list_starred"))
                        .foregroundStyle(theme.support10)
                        .accessibilityLabel(L10n.statusStarred)
                }
            }

            HStack(spacing: 8) {
                if let subtitleImage {
                    icon(Image(subtitleImage).renderingMode(.template))
                        .accessibilityHidden(true)
                } else if episode.downloaded(pathFinder: DownloadManager.shared) {
                    icon(Image("list_downloaded"))
                        .accessibilityLabel(L10n.statusDownloaded)
                }
                Text(subtitle)
                    .font(size: 13, style: .footnote)
                    .lineLimit(1)
            }
            .foregroundStyle(theme.primaryText02)
        }
    }

    private var imageSize: CGFloat {
        max(56, scaledImageSize)
    }

    private func icon(_ image: Image) -> some View {
        let size = max(16, scaledIconSize)
        return image
            .resizable()
            .frame(width: size, height: size)
    }
}

fileprivate struct PlaylistEpisodeImageViewWrapper: UIViewRepresentable {
    let episode: BaseEpisode
    let size: PodcastThumbnailSize

    func makeUIView(context: Context) -> PodcastImageView {
        PodcastImageView()
    }

    func updateUIView(_ podcastImageView: PodcastImageView, context: Context) {
        if let userEpisode = episode as? UserEpisode {
            podcastImageView.setUserEpisode(uuid: userEpisode.uuid, size: size)
        } else {
            podcastImageView.setPodcast(uuid: episode.parentIdentifier(), size: size)
        }
    }
}
