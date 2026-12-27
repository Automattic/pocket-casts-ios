import Foundation
import PocketCastsDataModel
import PocketCastsUtils

enum ArchiveHelper {
    static func archiveTimeToText(_ time: TimeInterval) -> String {
        if time < 0 {
            return L10n.timeFormatNever.localizedCapitalized
        } else if time == 0 {
            return L10n.afterPlaying
        } else if time == 24.hours {
            return L10n.settingsAutoArchive24Hours
        } else if time == 2.days {
            return L10n.settingsAutoArchive2Days
        } else if time == 1.week {
            return L10n.settingsAutoArchive1Week
        } else if time == 2.weeks {
            return L10n.settingsAutoArchive2Weeks
        } else if time == 30.days {
            return L10n.settingsAutoArchive30Days
        } else if time == 90.days {
            return L10n.settingsAutoArchive3Months
        } else {
            return "TODO"
        }
    }

    static func applyAutoArchivingToPodcast(_ podcast: Podcast?) {
        guard let podcast else { return }

        let afterPlayedTime = podcast.overrideGlobalArchive ? podcast.autoArchivePlayedAfter : Settings.autoArchivePlayedAfter()
        let afterInactiveTime = podcast.overrideGlobalArchive ? podcast.autoArchiveInactiveAfter : Settings.autoArchiveInactiveAfter()
        let episodeLimit = podcast.overrideGlobalArchive ? podcast.autoArchiveEpisodeLimit : 0
        let archiveStarred = Settings.archiveStarredEpisodes()

        if afterPlayedTime > 0 {
            let playedRemoveTime = Date().addingTimeInterval(-afterPlayedTime)
            var playedRemoveQuery = "podcast_id == ? AND archived = 0 AND playingStatus = 3 AND lastPlaybackInteractionDate IS NOT NULL AND lastPlaybackInteractionDate < ?"
            if !archiveStarred {
                playedRemoveQuery += " AND keepEpisode <> 1"
            }

            removeEpisodesMatchingQuery(playedRemoveQuery, arguments: [podcast.id, playedRemoveTime])
        }

        if afterInactiveTime > 0 {
            let inactiveRemoveTime = Date().addingTimeInterval(-afterInactiveTime)
            var inactiveRemoveQuery = "podcast_id = ? AND archived = 0 AND NOT (addedDate > ? OR (CASE WHEN lastPlaybackInteractionDate IS NULL THEN 0 ELSE lastPlaybackInteractionDate END) > ? OR lastDownloadAttemptDate > ? OR lastArchiveInteractionDate > ?)"
            if !archiveStarred {
                inactiveRemoveQuery += " AND keepEpisode <> 1"
            }
            removeEpisodesMatchingQuery(inactiveRemoveQuery, arguments: [podcast.id, inactiveRemoveTime, inactiveRemoveTime, inactiveRemoveTime, inactiveRemoveTime])
        }

        if episodeLimit > 0 {
            // Apply the limit before filtering. Archived and exempt episodes still count toward it.
            let query = """
            SELECT * FROM (
                SELECT * FROM \(DataManager.episodeTableName)
                WHERE podcast_id = ? AND id <> 0
                ORDER BY publishedDate DESC, addedDate DESC
                LIMIT -1 OFFSET ?
            )
            WHERE archived = 0 AND excludeFromEpisodeLimit = 0
            """
            let currentlyPlayingUuid = PlaybackManager.shared.isPlaying ? PlaybackManager.shared.currentEpisode?.uuid : nil
            let episodes = DataManager.shared.findPlaylistEpisodesWhere(query: query, arguments: [podcast.id, episodeLimit])
            for episode in episodes {
                if (!archiveStarred && episode.keepEpisode) || episode.uuid == currentlyPlayingUuid { continue }

                EpisodeManager.archiveEpisode(episode: episode, fireNotification: false, userInitiated: false)
            }
        }
    }

    private static func removeEpisodesMatchingQuery(_ query: String, arguments: [Any]) {
        let removableEpisodes = DataManager.shared.findEpisodesWhere(customWhere: query, arguments: arguments)
        for episode in removableEpisodes {
            EpisodeManager.archiveEpisode(episode: episode, fireNotification: false, userInitiated: false)
        }
    }
}
