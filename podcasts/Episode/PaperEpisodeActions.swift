import PocketCastsDataModel
import PocketCastsUtils
import SwiftUI

/// The actions under an episode's headline on its details screen, ruled into columns around a play button
struct PaperEpisodeActionsView: View {
    let episode: Episode
    let isPlaying: Bool
    let onPlay: () -> Void
    let onDownload: () -> Void
    let onAdd: () -> Void
    let onPlayStatus: () -> Void
    let onArchive: () -> Void

    @EnvironmentObject private var theme: Theme

    var body: some View {
        VStack(spacing: 0) {
            PaperDoubleRule()

            HStack(spacing: 0) {
                let download = PaperDownloadState(episode: episode)
                column(download.image, download.title, label: download.accessibilityLabel, tint: download.tint(theme: theme), action: onDownload)
                columnRule
                column(Image(PlaybackManager.shared.inUpNext(episode: episode) ? "list_upnext" : "episode-add"), L10n.episodeDetailAdd, action: onAdd)

                playButton

                column(Image(episode.played() ? "episode-markunplayed" : "episode-markasplayed"),
                       episode.played() ? L10n.statusUnplayed : L10n.statusPlayed,
                       label: episode.played() ? L10n.markUnplayedShort : L10n.markPlayedShort,
                       action: onPlayStatus)
                columnRule
                column(Image(episode.archived ? "episode-unarchive" : "episode-archive"),
                       episode.archived ? L10n.unarchive : L10n.archive,
                       action: onArchive)
            }
            .padding(.vertical, 10)

            Rectangle()
                .fill(theme.primaryText01)
                .frame(height: 1)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var playButton: some View {
        Button(action: onPlay) {
            VStack(spacing: 4) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 26))

                Text(episode.displayableTimeLeft())
                    .font(.custom("Charter-Bold", size: 14, relativeTo: .footnote))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(theme.primaryUi01)
            .padding(.horizontal, 8)
            .frame(width: 92, height: 92)
            .background(Circle().fill(theme.primaryText01))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
        .accessibilityLabel("\(isPlaying ? L10n.pause : L10n.play), \(episode.displayableTimeLeft())")
    }

    private func column(_ icon: Image, _ title: String, label: String? = nil, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                icon
                    .renderingMode(.template)
                    .foregroundStyle(tint ?? theme.primaryText01)
                    .frame(height: 24)

                Text(title)
                    .font(size: 12, style: .caption, design: .serif)
                    .italic()
                    .foregroundStyle(theme.primaryText02)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label ?? title)
    }

    private var columnRule: some View {
        Rectangle()
            .fill(theme.primaryUi05)
            .frame(width: 1, height: 44)
    }
}

struct PaperDoubleRule: View {
    @EnvironmentObject private var theme: Theme

    var body: some View {
        VStack(spacing: 2) {
            rule
            rule
        }
    }

    private var rule: some View {
        Rectangle()
            .fill(theme.primaryText01)
            .frame(height: 1)
    }
}

/// How the download button looks for an episode
struct PaperDownloadState {
    let image: Image
    let title: String
    let accessibilityLabel: String
    private let isDownloaded: Bool

    init(episode: Episode) {
        isDownloaded = episode.downloaded(pathFinder: DownloadManager.shared)

        if isDownloaded {
            image = Image("episode-downloaded")
            title = SizeFormatter.shared.noDecimalFormat(bytes: episode.sizeInBytes)
            accessibilityLabel = L10n.removeDownload
        } else if episode.queued() || episode.downloading() || episode.waitingForWifi() {
            image = Image(systemName: "xmark.circle")
            if episode.waitingForWifi() {
                title = L10n.cancel
            } else {
                title = DownloadManager.shared.progressManager.progress(forEpisodeUuid: episode.uuid)?.percentageProgressAsString() ?? L10n.podcastDetailsQueued
            }
            accessibilityLabel = L10n.cancelDownload
        } else {
            image = Image("episode-download")
            let size = episode.sizeInBytes == 0 ? "" : SizeFormatter.shared.noDecimalFormat(bytes: episode.sizeInBytes)
            title = size.isEmpty ? L10n.download : size
            accessibilityLabel = L10n.download
        }
    }

    func tint(theme: Theme) -> Color {
        isDownloaded ? Color(AppTheme.successGreen()) : theme.primaryText01
    }
}
