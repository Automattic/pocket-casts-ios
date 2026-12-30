import Combine
import Foundation
import PocketCastsServer

extension Publishers {
    enum Notification {
        // Playback
        static var playbackStarted: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.playbackStarted) }
        static var playbackEnded: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.playbackEnded) }
        static var playbackPaused: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.playbackPaused) }

        static var playbackProgress: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.playbackProgress) }
        static var episodeDurationChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.episodeDurationChanged) }
        static var progressUpdated: some Publisher<Foundation.Notification, Never> { Merge(playbackProgress, episodeDurationChanged) }

        static var playbackTrackChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.playbackTrackChanged) }
        static var playbackChanged: some Publisher<Foundation.Notification, Never> { Merge4(playbackStarted, playbackEnded, playbackPaused, playbackTrackChanged) }
        static var podcastChapterChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.podcastChapterChanged) }
        static var podcastChaptersDidUpdate: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.podcastChaptersDidUpdate) }
        static var playbackEffectsChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.playbackEffectsChanged) }

        // Episode Status Changes
        static var episodeArchiveStatusChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.episodeArchiveStatusChanged, object: nil) }
        static var episodePlayStatusChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.episodePlayStatusChanged, object: nil) }
        static var episodeStarredChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.episodeStarredChanged, object: nil) }
        static var userEpisodeDeleted: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.userEpisodeDeleted, object: nil) }
        static var userEpisodesRefreshed: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: ServerNotifications.userEpisodesRefreshed, object: nil) }

        // Episode Download
        static var downloadProgress: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.downloadProgress) }
        static var episodeDownloadStatusChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.episodeDownloadStatusChanged) }
        static var episodeDownloaded: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.episodeDownloaded) }
        static var downloadStatusChanged: some Publisher<Foundation.Notification, Never> { Merge(episodeDownloadStatusChanged, episodeDownloaded) }

        // Queue Changes
        static var upNextEpisodeAdded: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.upNextEpisodeAdded) }
        static var upNextEpisodeRemoved: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.upNextEpisodeRemoved) }
        static var upNextEpisodeChanged: some Publisher<Foundation.Notification, Never> { Merge(upNextEpisodeAdded, upNextEpisodeRemoved) }
        static var upNextQueueChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.upNextQueueChanged) }

        // Data Updates
        static var dataUpdated: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: WatchConstants.Notifications.dataUpdated, object: nil) }
        static var podcastUpdated: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.podcastUpdated) }
        static var folderChanged: NotificationCenter.Publisher { NotificationCenter.default.publisher(for: Constants.Notifications.folderChanged) }
    }
}
