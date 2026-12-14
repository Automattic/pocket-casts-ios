import Combine
import PocketCastsDataModel
import SwiftUI

/// Paper leads a podcast's episodes with the newest one, set like its details screen
struct PaperLeadStoryView: View {
    let playlist: AutoplayHelper.Playlist?
    let onAdd: (Episode) -> Void
    let onRemoveDownload: (Episode) -> Void

    @EnvironmentObject private var theme: Theme
    @State private var episode: Episode
    @State private var standfirst: String?
    @State private var isPlaying = false
    @State private var marks: [String] = []
    @State private var isInUpNext = false

    init(episode: Episode, playlist: AutoplayHelper.Playlist?, onAdd: @escaping (Episode) -> Void, onRemoveDownload: @escaping (Episode) -> Void) {
        self.playlist = playlist
        self.onAdd = onAdd
        self.onRemoveDownload = onRemoveDownload
        _episode = State(initialValue: episode)
        _standfirst = State(initialValue: PaperStandfirsts.shared.standfirst(for: episode))
    }

    private static let changes = Publishers.MergeMany([
        Constants.Notifications.playbackStarted,
        Constants.Notifications.playbackPaused,
        Constants.Notifications.playbackEnded,
        Constants.Notifications.playbackProgress,
        Constants.Notifications.playbackTrackChanged,
        Constants.Notifications.playbackFailed,
        Constants.Notifications.episodePlayStatusChanged,
        Constants.Notifications.episodeArchiveStatusChanged,
        Constants.Notifications.episodeStarredChanged,
        Constants.Notifications.episodeDownloaded,
        Constants.Notifications.episodeDownloadStatusChanged,
        Constants.Notifications.downloadProgress,
        Constants.Notifications.upNextEpisodeAdded,
        Constants.Notifications.upNextEpisodeRemoved,
        Constants.Notifications.upNextQueueChanged
    ].map { NotificationCenter.default.publisher(for: $0) })
        .receive(on: DispatchQueue.main)

    var body: some View {
        PaperEpisodeHeaderView(episode: episode, standfirst: standfirst) {
            actions
        }
            .padding(.vertical, 16)
            .opacity(episode.played() || episode.archived ? 0.5 : 1)
            .onAppear(perform: update)
            .onReceive(Self.changes) { _ in update() }
            .task {
                guard standfirst == nil else { return }

                standfirst = await PaperStandfirsts.shared.loadStandfirst(episodeUuid: episode.uuid, podcastUuid: episode.podcastUuid)
            }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                playButton

                ForEach(marks, id: \.self) { mark in
                    Image(mark)
                        .renderingMode(.template)
                        .foregroundStyle(theme.primaryText02)
                }

                Spacer(minLength: 0)

                iconButton(Image(isInUpNext ? "list_upnext" : "episode-add"), label: L10n.episodeDetailAdd, tint: theme.primaryText01) {
                    onAdd(episode)
                }

                let download = PaperDownloadState(episode: episode)
                iconButton(download.image, label: download.accessibilityLabel, tint: download.tint(theme: theme), action: toggleDownload)
            }

            PaperDoubleRule()
        }
    }

    private var playButton: some View {
        Button(action: playOrPause) {
            HStack(spacing: 8) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 13))

                Text("\(isPlaying ? L10n.pause : L10n.play) · \(episode.displayableTimeLeft())")
                    .font(.custom("Charter-Bold", size: 15, relativeTo: .subheadline))
            }
            .foregroundStyle(theme.primaryUi01)
            .padding(.horizontal, 20)
            .frame(minHeight: 44)
            .background(Capsule().fill(theme.primaryText01))
        }
        .buttonStyle(.plain)
    }

    private func iconButton(_ icon: Image, label: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            icon
                .renderingMode(.template)
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func update() {
        episode = DataManager.shared.findEpisode(uuid: episode.uuid) ?? episode
        isPlaying = PlaybackManager.shared.isActivelyPlaying(episodeUuid: episode.uuid)
        isInUpNext = PlaybackManager.shared.inUpNext(episode: episode)
        marks = [
            episode.keepEpisode ? "list_starred" : nil,
            episode.downloadFailed() || episode.playbackError() ? "list_downloadfailed" : nil,
            episode.archived ? "list_archived" : nil
        ].compactMap { $0 }
    }

    private func playOrPause() {
        if PlaybackManager.shared.isActivelyPlaying(episodeUuid: episode.uuid) {
            PlaybackActionHelper.pause()
        } else {
            PlaybackActionHelper.play(episode: episode, playlist: playlist)
        }
    }

    private func toggleDownload() {
        AnalyticsEpisodeHelper.shared.currentSource = .podcastScreen

        if episode.downloaded(pathFinder: DownloadManager.shared) {
            onRemoveDownload(episode)
        } else if episode.downloading() || episode.queued() || episode.waitingForWifi() {
            PlaybackActionHelper.stopDownload(episodeUuid: episode.uuid)
        } else {
            PlaybackActionHelper.download(episodeUuid: episode.uuid)
        }
    }
}
