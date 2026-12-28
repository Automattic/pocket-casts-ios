import SwiftUI
import PocketCastsDataModel

/// A read-only episode row that matches the design of the Up Next list
struct EpisodeRow: View {
    enum Style {
        /// Shows the time left, and the starred and downloaded icons
        case upNext
        /// Like `upNext`, but also marks archived and unavailable episodes, and dims the ones that are finished
        case playlist
        /// Shows only what other people can see: no progress, starred or downloaded status
        case profile
    }

    @EnvironmentObject private var theme: Theme

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var scaledImageSize: CGFloat = 56
    @ScaledMetric(relativeTo: .largeTitle) private var scaledIconSize: CGFloat = 16

    let episode: BaseEpisode
    var style: Style = .upNext
    var horizontalPadding: CGFloat = 16
    var showsDivider = true

    var body: some View {
        HStack(spacing: 12) {
            artwork
            details
        }
        .opacity(isDimmed ? 0.5 : 1)
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
        .overlay(alignment: .bottom) {
            if showsDivider {
                HairlineSeparator(color: theme.primaryUi05)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var artwork: some View {
        let size = max(56, scaledImageSize)
        return EpisodeRowArtwork(episode: episode)
            .frame(width: size, height: size)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(EpisodeDateHelper.formattedDate(for: episode, indicatorColor: theme.primaryText01))
                .font(size: 11, style: .caption2, weight: .semibold)
                .foregroundStyle(theme.primaryText02)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)

            HStack(spacing: 5) {
                Text(episode.displayableTitle())
                    .font(size: 15, style: .subheadline, weight: .medium)
                    .foregroundStyle(theme.primaryText01)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isStarred {
                    icon("list_starred")
                        .foregroundStyle(theme.support10)
                }
            }

            HStack(spacing: 8) {
                if let availability {
                    icon(availability.icon, renderingMode: .template)
                } else if isDownloaded {
                    icon("list_downloaded")
                }
                Text(info)
                    .font(size: 13, style: .footnote)
                    .lineLimit(1)
            }
            .foregroundStyle(theme.primaryText02)
        }
    }

    private func icon(_ name: String, renderingMode: Image.TemplateRenderingMode? = nil) -> some View {
        let size = max(16, scaledIconSize)
        return Image(name)
            .renderingMode(renderingMode)
            .resizable()
            .frame(width: size, height: size)
    }
}

// MARK: - Episode State

private extension EpisodeRow {
    var isStarred: Bool {
        style != .profile && episode.keepEpisode
    }

    var isDownloaded: Bool {
        style != .profile && episode.downloaded(pathFinder: DownloadManager.shared)
    }

    var isDimmed: Bool {
        style == .playlist && (episode.played() || episode.archived || episode.wasDeleted)
    }

    var availability: (icon: String, title: String)? {
        guard style == .playlist else { return nil }

        if episode.wasDeleted {
            return ("option-cross-circle", L10n.podcastUnavailable)
        } else if episode.archived {
            return ("list_archived", L10n.podcastArchived)
        }
        return nil
    }

    var isMissingUpload: Bool {
        (episode as? UserEpisode)?.uploadStatus == UploadStatus.missing.rawValue
    }

    var info: String {
        if style == .profile {
            return episode.displayableDuration
        }
        if isMissingUpload {
            return L10n.downloadErrorNotUploaded
        }
        return [availability?.title, episode.displayableTimeLeft()].compactMap { $0 }.joined(separator: " • ")
    }

    var accessibilityLabel: String {
        let date = String(EpisodeDateHelper.formattedDate(for: episode, indicatorColor: theme.primaryText01).characters)
        var parts = [
            date.replacingOccurrences(of: "•", with: ","),
            episode.subTitle(),
            episode.displayableTitle(),
            info.replacingOccurrences(of: "•", with: ",")
        ]
        if style == .playlist, episode.played() {
            parts.append(L10n.statusPlayed)
        }
        if isStarred {
            parts.append(L10n.statusStarred)
        }
        if isDownloaded {
            parts.append(L10n.statusDownloaded)
        }
        return parts.joined(separator: ". ")
    }
}

// MARK: - Artwork

private struct EpisodeRowArtwork: UIViewRepresentable {
    let episode: BaseEpisode

    func makeUIView(context: Context) -> PodcastImageView {
        PodcastImageView()
    }

    func updateUIView(_ imageView: PodcastImageView, context: Context) {
        if let episode = episode as? UserEpisode {
            imageView.setUserEpisode(uuid: episode.uuid, size: .list)
        } else {
            imageView.setPodcast(uuid: episode.parentIdentifier(), size: .list)
        }
    }
}
