import Foundation
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils

class EpisodeManager: NSObject {
    static var analyticsHelper = AnalyticsEpisodeHelper.shared

    class func markAsPlayed(episode: BaseEpisode, fireNotification: Bool, userInitiated: Bool = true) {
        // request to remove it from the download queue, just in case it's in there
        DownloadManager.shared.removeFromQueue(episodeUuid: episode.uuid, fireNotification: fireNotification, userInitiated: true)

        // if the episode is currently playing then we should probably kill that
        // we always fire the episode removed notification here. It's a bit dodgy but the boolean applies to the episode meta data update
        PlaybackManager.shared.removeIfPlayingOrQueued(episode: episode, fireNotification: true)

        DataManager.shared.saveEpisode(playingStatus: .completed, episode: episode, updateSyncFlag: SyncManager.isUserLoggedIn())

        #if !APPCLIP
        if shouldArchiveOnCompletion(episode: episode) {
            if let episode = episode as? Episode {
                archiveEpisode(episode: episode, fireNotification: false, userInitiated: false)
            } else if let episode = episode as? UserEpisode {
                if Settings.userEpisodeRemoveFileAfterPlaying {
                    UserEpisodeManager.deleteFromDevice(userEpisode: episode)
                }
                if Settings.userEpisodeRemoveFromCloudAfterPlaying() {
                    UserEpisodeManager.deleteFromCloud(episode: episode)
                }
            }
        }
        #endif

        if fireNotification {
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodePlayStatusChanged, object: episode.uuid)
        }

        if userInitiated {
            analyticsHelper.markAsPlayed(episode: episode)
        }
    }

    class func bulkMarkAsPlayed(episodes: [BaseEpisode], updateSyncFlag: Bool) {
        guard !episodes.isEmpty else { return }
        var episodesToArchive = [Episode]()
        var episodesToMarkAsPlayed = [Episode]()
        var userEpisodeToMarkAsPlayed = [UserEpisode]()

        var episodesMinusCurrent = episodes
        var currentEpisodeToMarkAsPlayed: BaseEpisode?

        if let currentEpisode = PlaybackManager.shared.currentEpisode, let index = episodes.firstIndex(where: { $0.uuid == currentEpisode.uuid }) {
            episodesMinusCurrent.remove(at: index)
            currentEpisodeToMarkAsPlayed = currentEpisode
        }

        for baseEpisode in episodesMinusCurrent {
            DownloadManager.shared.removeFromQueue(episodeUuid: baseEpisode.uuid, fireNotification: false, userInitiated: true)

            if let userEpisode = baseEpisode as? UserEpisode {
                userEpisodeToMarkAsPlayed.append(userEpisode)
            } else if let episode = baseEpisode as? Episode {
                if shouldArchiveOnCompletion(episode: episode) {
                    episodesToArchive.append(episode)

                    deleteFiles(for: episode)
                } else {
                    episodesToMarkAsPlayed.append(episode)
                }
            }
        }
        let uuids = episodesMinusCurrent.map(\.uuid)
        PlaybackManager.shared.bulkRemoveQueued(uuids: uuids)

        if !episodesToArchive.isEmpty {
            DataManager.shared.bulkArchive(episodes: episodesToArchive, markAsNotDownloaded: true, markAsPlayed: true, updateSyncFlag: updateSyncFlag)
        }

        if !episodesToMarkAsPlayed.isEmpty {
            DataManager.shared.bulkMarkAsPlayed(episodes: episodesToMarkAsPlayed, updateSyncFlag: updateSyncFlag)
        }

        if !userEpisodeToMarkAsPlayed.isEmpty {
            DataManager.shared.bulkMarkAsPlayed(episodes: userEpisodeToMarkAsPlayed, updateSyncFlag: updateSyncFlag)

            #if !APPCLIP
            userEpisodeToMarkAsPlayed.forEach { userEpisode in
                // Do this last as it may delete the episode from the database
                if Settings.userEpisodeRemoveFileAfterPlaying {
                    UserEpisodeManager.deleteFromDevice(userEpisode: userEpisode, removeFromPlaybackQueue: false)
                }
                if Settings.userEpisodeRemoveFromCloudAfterPlaying() {
                    UserEpisodeManager.deleteFromCloud(episode: userEpisode, removeFromPlaybackQueue: false)
                }
            }
            #endif
        }
        if let currentEpisode = currentEpisodeToMarkAsPlayed {
            markAsPlayed(episode: currentEpisode, fireNotification: true, userInitiated: false)
        }
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.manyEpisodesChanged)

        analyticsHelper.bulkMarkAsPlayed(count: episodesMinusCurrent.count)
    }

    class func deleteDownloadedFiles(episode: BaseEpisode, userInitated: Bool = false, dataManager: DataManager = .shared) {
        deleteFiles(for: episode)

        if episode.episodeStatus != DownloadStatus.notDownloaded.rawValue {
            episode.episodeStatus = DownloadStatus.notDownloaded.rawValue
            episode.autoDownloadStatus = AutoDownloadStatus.userDeletedFile.rawValue
            episode.cachedFrameCount = 0
            dataManager.save(episode: episode)
        }

        if userInitated {
            analyticsHelper.downloadDeleted(episode: episode)
        }
    }

    class func markEpisodeAsPlayedExternal(_ episode: Episode) {
        // request to remove it from the download queue, just in case it's in there
        DownloadManager.shared.removeFromQueue(episodeUuid: episode.uuid, fireNotification: false, userInitiated: true)

        // if the episode is currently playing then we should probably kill that
        // we always fire the episode removed notification here. It's a bit dodgy but the boolean applies to the episode meta data update
        PlaybackManager.shared.removeIfPlayingOrQueued(episode: episode, fireNotification: true, saveCurrentEpisode: false)
        DataManager.shared.saveEpisode(playingStatus: .completed, episode: episode, updateSyncFlag: false)

        if episode.shouldArchiveOnCompletion(), !episode.archived {
            archiveEpisode(episode: episode, fireNotification: false, removeFromPlayer: false)
        }
    }

    class func markAsUnplayed(episode: BaseEpisode, fireNotification: Bool, userInitiated: Bool = true) {
        let updateSyncFlag = SyncManager.isUserLoggedIn()

        DataManager.shared.saveEpisode(playingStatus: .notPlayed, episode: episode, updateSyncFlag: updateSyncFlag)
        DataManager.shared.saveEpisode(playedUpTo: 0, episode: episode, updateSyncFlag: updateSyncFlag)
        if let episode = episode as? Episode {
            DataManager.shared.saveEpisode(archived: false, episode: episode, updateSyncFlag: updateSyncFlag)
        }

        if fireNotification {
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodePlayStatusChanged, object: episode.uuid)
        }

        if userInitiated {
            analyticsHelper.markAsUnplayed(episode: episode)
        }
    }

    class func bulkMarkAsUnPlayed(_ baseEpisodes: [BaseEpisode]) {
        DataManager.shared.bulkMarkAsUnPlayed(baseEpisodes: baseEpisodes, updateSyncFlag: SyncManager.isUserLoggedIn())
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.manyEpisodesChanged)

        analyticsHelper.bulkMarkAsUnplayed(count: baseEpisodes.count)
    }

    class func archiveEpisode(episode: Episode, fireNotification: Bool, removeFromPlayer: Bool = true, userInitiated: Bool = true) {
        FileLog.shared.addMessage("Archive episode \(episode.displayableTitle()), fireNotification? \(fireNotification), removeFromPlayer? \(removeFromPlayer) userInitiated? \(userInitiated)")
        // request to remove it from the download queue, just in case it's in there
        DownloadManager.shared.removeFromQueue(episodeUuid: episode.uuid, fireNotification: fireNotification, userInitiated: true)

        if removeFromPlayer {
            // we always fire the episode removed notification here. It's a bit dodgy but the boolean applies to the episode meta data update
            PlaybackManager.shared.removeIfPlayingOrQueued(episode: episode, fireNotification: true)
        }

        DataManager.shared.saveEpisode(archived: true, episode: episode, updateSyncFlag: SyncManager.isUserLoggedIn())

        if let latestEpisode = DataManager.shared.findEpisode(uuid: episode.uuid) {
            deleteDownloadedFiles(episode: latestEpisode, userInitated: false)
        }

        if fireNotification {
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodeArchiveStatusChanged, object: episode.uuid)
        }

        if userInitiated {
            analyticsHelper.archiveEpisode(episode)
        }
    }

    class func archiveEpisodeExternal(_ episode: Episode) {
        DownloadManager.shared.removeFromQueue(episodeUuid: episode.uuid, fireNotification: false, userInitiated: false)
        PlaybackManager.shared.removeIfPlayingOrQueued(episode: episode, fireNotification: true, saveCurrentEpisode: false)

        DataManager.shared.saveEpisode(archived: true, episode: episode, updateSyncFlag: false)
        if let latestEpisode = DataManager.shared.findEpisode(uuid: episode.uuid) {
            deleteDownloadedFiles(episode: latestEpisode, userInitated: false)
        }
    }

    class func bulkArchive(episodes: [Episode], removeFromPlayer: Bool = true, updateSyncFlag: Bool) {
        for episode in episodes {
            // request to remove it from the download queue, just in case it's in there
            DownloadManager.shared.removeFromQueue(episodeUuid: episode.uuid, fireNotification: false, userInitiated: true)

            deleteFiles(for: episode)
        }
        DataManager.shared.bulkArchive(episodes: episodes, markAsNotDownloaded: true, markAsPlayed: false, updateSyncFlag: updateSyncFlag)

        if removeFromPlayer {
            let uuids = episodes.map(\.uuid)
            PlaybackManager.shared.bulkRemoveQueued(uuids: uuids)
        }
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.manyEpisodesChanged)

        analyticsHelper.bulkArchiveEpisodes(count: episodes.count)
    }

    class func unarchiveEpisode(episode: Episode, fireNotification: Bool, userInitiated: Bool = true) {
        DataManager.shared.saveEpisode(archived: false, episode: episode, updateSyncFlag: SyncManager.isUserLoggedIn())

        // if this podcast has an episode limit, flag this episode as being manually excluded from that limit
        if let parentPodcast = episode.parentPodcast() {
            if parentPodcast.autoArchivePlayedAfter > 0 {
                DataManager.shared.saveEpisode(excludeFromEpisodeLimit: true, episode: episode)
            }
        }

        if fireNotification {
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodeArchiveStatusChanged, object: episode.uuid)
        }

        if userInitiated {
            analyticsHelper.unarchiveEpisode(episode)
        }
    }

    class func bulkUnarchive(episodes: [Episode], trackEvent: Bool = true) {
        DataManager.shared.bulkUnarchive(episodes: episodes, updateSyncFlag: SyncManager.isUserLoggedIn())

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.manyEpisodesChanged)

        if trackEvent {
            analyticsHelper.bulkUnarchiveEpisodes(count: episodes.count)
        }
    }

    class func removeListeningHistory(episodes: [BaseEpisode]) {
        for episode in episodes {
            DataManager.shared.clearEpisodePlaybackInteractionDate(episodeUuid: episode.uuid)
        }
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.listeningHistoryChanged)
        analyticsHelper.bulkRemoveFromListeningHistory(count: episodes.count)
    }

    class func deleteAllEpisodesInPodcast(id: Int64) {
        let episodes = DataManager.shared.allEpisodes(forPodcastId: id)
        if episodes.count < 1 { return }

        // make sure all the episodes are removed from the playback and download queues, as well as have their files deleted
        for episode in episodes {
            PlaybackManager.shared.removeIfPlayingOrQueued(episode: episode, fireNotification: false)

            DownloadManager.shared.removeFromQueue(episode: episode, fireNotification: false, userInitiated: false)
            deleteFiles(for: episode)
        }

        // then bulk delete all the episodes
        DataManager.shared.deleteAllEpisodesInPodcast(podcastId: id)
    }

    @objc class func setStarred(_ starred: Bool, episode: Episode, updateSyncStatus: Bool) {
        if starred == episode.keepEpisode { return } // we've already set this, no need to reset it again

        DataManager.shared.saveEpisode(starred: starred, episode: episode, updateSyncFlag: updateSyncStatus)

        // special case if the starred status of the now playing episode is changed, tell the player to update it
        // we do this before sending notifications so that other parts of the app that grab the now playing episode get the one with the right star status
        if PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid) {
            PlaybackManager.shared.nowPlayingStarredChanged()
        }

        if updateSyncStatus {
            ApiServerHandler.shared.saveStarred(episode: episode)
        }

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodeStarredChanged, object: episode.uuid)

        if starred {
            analyticsHelper.star(episode: episode)
        } else {
            analyticsHelper.unstar(episode: episode)
        }
    }

    class func bulkSetStarred(_ starred: Bool, episodes: [Episode], updateSyncStatus: Bool) {
        DataManager.shared.bulkSetStarred(starred: starred, episodes: episodes, updateSyncStatus: updateSyncStatus)
        if let currentEpisode = PlaybackManager.shared.currentEpisode as? Episode, episodes.contains(currentEpisode) {
            PlaybackManager.shared.nowPlayingStarredChanged()
        }
        if updateSyncStatus {
            RefreshManager.shared.refreshPodcasts(forceEvenIfRefreshedRecently: true)
        }
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.manyEpisodesChanged)

        if starred {
            analyticsHelper.bulkStar(count: episodes.count)
        } else {
            analyticsHelper.bulkUnstar(count: episodes.count)
        }
    }

    class func deleteAllDownloadedFiles(unplayed: Bool, inProgress: Bool, played: Bool, includeStarred: Bool) {
        if unplayed {
            let episodes = allDownloadEpisodesWithStatus(.notPlayed, includeStarred: includeStarred)
            deleteDownloadedFiles(for: episodes)
        }
        if inProgress {
            let episodes = allDownloadEpisodesWithStatus(.inProgress, includeStarred: includeStarred)
            deleteDownloadedFiles(for: episodes)
        }
        if played {
            let episodes = allDownloadEpisodesWithStatus(.completed, includeStarred: includeStarred)
            deleteDownloadedFiles(for: episodes)
        }

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.manyEpisodesChanged)
    }

    class func downloadSizeOfAllEpisodes() -> UInt64 {
        let episodes = allDownloadedEpisodes()

        return fileSize(for: episodes)
    }

    class func downloadSizeOfUnplayedEpisodes(includeStarred: Bool) -> UInt64 {
        let episodes = allDownloadEpisodesWithStatus(.notPlayed, includeStarred: includeStarred)

        return fileSize(for: episodes)
    }

    class func downloadSizeOfInProgressEpisodes(includeStarred: Bool) -> UInt64 {
        let episodes = allDownloadEpisodesWithStatus(.inProgress, includeStarred: includeStarred)

        return fileSize(for: episodes)
    }

    class func downloadSizeOfPlayedEpisodes(includeStarred: Bool) -> UInt64 {
        let episodes = allDownloadEpisodesWithStatus(.completed, includeStarred: includeStarred)

        return fileSize(for: episodes)
    }

    class func cleanupUnusedBuffers(episode: BaseEpisode) {
        guard episode.episodeStatus == DownloadStatus.downloadedForStreaming.rawValue else { return }

        deleteDownloadedFiles(episode: episode)
    }

    class func cleanupAllUnusedEpisodeBuffers() {
        let episodes = allBufferedEpisodes()
        for (index, episode) in episodes.enumerated() {
            guard let lastPlaybackDate = episode.lastPlaybackInteractionDate else {
                deleteDownloadedFiles(episode: episode)

                continue
            }

            // we don't want a huge number of these so if we're over 5, blow the oldest ones away
            if index >= 5, !PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid) {
                deleteDownloadedFiles(episode: episode)

                continue
            }

            // delete episodes older than a week that we're not currently playing
            if fabs(lastPlaybackDate.timeIntervalSinceNow) > 1.week, !PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid) {
                deleteDownloadedFiles(episode: episode)
            }
        }
    }

    /// Deletes every file cached while streaming, and the unfinished downloads that are no longer in progress,
    /// except for the episode that's playing.
    class func deleteAllEpisodeBuffers() {
        for episode in allBufferedEpisodes() where !PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid) {
            deleteDownloadedFiles(episode: episode)
        }

        let folderPath = DownloadManager.shared.tempDownloadFolder
        var unusedFiles: [String] = []
        enumerateTmpFolder(folderPath: folderPath) { tmpFile, _ in
            let uuid = (tmpFile as NSString).deletingPathExtension
            guard !PlaybackManager.shared.isCurrentEpisode(uuid: uuid) else { return }
            if let episode = DataManager.shared.findBaseEpisode(uuid: uuid),
               episode.downloading() || episode.queued() || DownloadManager.shared.isEpisodeDownloading(episode) {
                return
            }
            unusedFiles.append(tmpFile)
        }
        for tmpFile in unusedFiles {
            StorageManager.removeItem(at: URL(fileURLWithPath: (folderPath as NSString).appendingPathComponent(tmpFile)))
        }
    }

    private class func enumerateTmpFolder(folderPath: String, _ body: (String, [FileAttributeKey: Any]) -> Void) {
        let fileManager = FileManager.default
        guard let folderEnum = fileManager.enumerator(atPath: folderPath) else { return }
        while let tmpFile = folderEnum.nextObject() as? String {
            let fullFilePath = (folderPath as NSString).appendingPathComponent(tmpFile)
            guard let attributes = try? fileManager.attributesOfItem(atPath: fullFilePath) else { continue }
            body(tmpFile, attributes)
        }
    }

    class func cleanUpTmpFolder(folderPath: String = DownloadManager.shared.tempDownloadFolder) {
        FileLog.shared.addMessage("Episode Manager: Starting removing the temporary orphan files")
        var totalFilesSize: UInt64 = 0
        enumerateTmpFolder(folderPath: folderPath) { tmpFile, attributes in
            guard let date = attributes[.modificationDate] as? Date,
                  Date.now.timeIntervalSince(date) > 1.week //A file that has been in the tmp folder for more than a week should no longer be actively used
            else {
                return
            }
            let fileSize = attributes[.size] as? UInt64 ?? 0
            let fullFilePath = (folderPath as NSString).appendingPathComponent(tmpFile)
            FileLog.shared.addMessage("Episode Manager: Removing the following orphan file \(tmpFile)")
            if StorageManager.removeItem(at: URL(fileURLWithPath: fullFilePath)) {
                totalFilesSize += fileSize
            } else {
                FileLog.shared.addMessage("Episode Manager: Failed to remove the following orphan file \(tmpFile)")
            }
        }
        let formatFileSizes = SizeFormatter.shared.noDecimalFormat(bytes: Int64(totalFilesSize))
        FileLog.shared.addMessage("Episode Manager: Ending removing the temporary orphan files. Removed \(formatFileSizes)")
    }

    class func tmpFolderSize(folderPath: String = DownloadManager.shared.tempDownloadFolder) -> UInt64 {
        var totalFilesSize: UInt64 = 0
        enumerateTmpFolder(folderPath: folderPath) { _, attributes in
            totalFilesSize += attributes[.size] as? UInt64 ?? 0
        }
        return totalFilesSize
    }

    /// Whether the episode has a usable HLS stream given the current feature-flag state — i.e. the HLS
    /// feature is enabled and the episode advertises a parseable HLS URL. This is a capability check, not
    /// a resolved-source check: a downloaded episode can still return `true` here even though it will play
    /// its local file (use `willPlayViaHLS` for the "what will actually play" question). Requires a
    /// parseable url so this stays consistent with `urlForEpisode`, which falls back to the progressive
    /// url when the HLS string can't be turned into a `URL`.
    class func hasHLSStream(_ episode: BaseEpisode) -> Bool {
        guard FeatureFlag.hls.enabled, let episode = episode as? Episode, let hlsUrl = episode.hlsUrl, !hlsUrl.isEmpty else {
            return false
        }
        return URL(string: hlsUrl) != nil
    }

    /// Whether the episode should be presented as video in the UI: either a native video podcast or an
    /// episode that will actually play its HLS stream. Downloaded episodes play their local (audio-only)
    /// file, so advertising a video icon for them would promise video the user won't get — hence
    /// `willPlayViaHLS` rather than `hasHLSStream`.
    class func isVideo(_ episode: BaseEpisode) -> Bool {
        episode.videoPodcast() || willPlayViaHLS(episode)
    }

    /// Whether the episode will actually play via HLS right now. Downloaded copies take precedence over
    /// the HLS stream in `urlForEpisode`, so a downloaded episode plays its local (progressive) file and
    /// is not treated as HLS — this distinguishes that case from `hasHLSStream`.
    class func willPlayViaHLS(_ episode: BaseEpisode) -> Bool {
        guard hasHLSStream(episode) else { return false }
        // The user can choose to watch a downloaded episode's video, which streams the HLS source instead
        // of its local (audio-only) file, so this takes precedence over the downloaded-copy checks below.
        if PlaybackManager.shared.shouldStreamVideoDespiteDownload(episode) { return true }
        if episode.downloaded(pathFinder: DownloadManager.shared) { return false }
        if let episode = episode as? Episode, episode.streamDownloaded(pathFinder: DownloadManager.shared) { return false }
        return true
    }

    class func url(for episode: BaseEpisode, streamingOnly: Bool = false) -> URL? {
        // Streaming the HLS video of a downloaded episode ignores the local (audio-only) file.
        let preferStreaming = streamingOnly || PlaybackManager.shared.shouldStreamVideoDespiteDownload(episode)
        if !preferStreaming {
            // For local playback, prefer downloaded files
            if episode.downloaded(pathFinder: DownloadManager.shared) {
                return URL(fileURLWithPath: episode.pathToDownloadedFile(pathFinder: DownloadManager.shared))
            } else if let episode = episode as? Episode, episode.streamDownloaded(pathFinder: DownloadManager.shared) {
                return URL(fileURLWithPath: episode.pathToDownloadedFile(pathFinder: DownloadManager.shared))
            }
        }

        // For streaming or when no local files, return remote URL
        if let episode = episode as? Episode {
            // When available, default to the HLS stream over the progressive file.
            // If the HLS url is malformed, fall through to the progressive url rather than failing.
            if hasHLSStream(episode), let hlsUrl = episode.hlsUrl, let url = URL(string: hlsUrl) {
                return url
            }
            if let url = episode.downloadUrl {
                return URL(string: url)
            }
        } else if let episode = episode as? UserEpisode {
            if let token = ServerSettings.syncingV2Token, episode.uploadStatus != UploadStatus.missing.rawValue {
                return URL(string: "\(ServerConstants.Urls.api())files/url/\(episode.uuid)?token=\(token)")
            }
        }

        return nil
    }

    class func shouldArchiveOnCompletion(episode: BaseEpisode) -> Bool {
        #if !APPCLIP
        if let episode = episode as? Episode {
            if let podcast = episode.parentPodcast(), podcast.overrideGlobalArchive {
                return podcast.autoArchivePlayedAfter == 0 && (Settings.archiveStarredEpisodes() || !episode.keepEpisode)
            }

            return Settings.autoArchivePlayedAfter() == 0 && (Settings.archiveStarredEpisodes() || !episode.keepEpisode)
        } else if let _ = episode as? UserEpisode {
            return Settings.userEpisodeRemoveFileAfterPlaying || Settings.userEpisodeRemoveFromCloudAfterPlaying()
        }
        #endif

        return false
    }

    private class func fileSize(for episodes: [Episode]) -> UInt64 {
        var fileSize = 0 as UInt64

        let fileManager = FileManager.default
        for episode in episodes {
            do {
                let fileDict = try fileManager.attributesOfItem(atPath: episode.pathToDownloadedFile(pathFinder: DownloadManager.shared))
                fileSize += fileDict[.size] as? UInt64 ?? 0
            } catch {}
        }

        return fileSize
    }

    private class func deleteDownloadedFiles(for episodes: [Episode]) {
        for episode in episodes {
            deleteDownloadedFiles(episode: episode)
        }
    }

    class func hasDownloadedEpisodes() -> Bool {
        let query = "episodeStatus == \(DownloadStatus.downloaded.rawValue) LIMIT 1"
        let list = DataManager.shared.findEpisodesWhere(customWhere: query, arguments: nil)
        return !list.isEmpty
    }

    private class func allDownloadedEpisodes() -> [Episode] {
        let query = "episodeStatus == \(DownloadStatus.downloaded.rawValue)"

        return DataManager.shared.findEpisodesWhere(customWhere: query, arguments: nil)
    }

    private class func allDownloadEpisodesWithStatus(_ playbackStatus: PlayingStatus, includeStarred: Bool) -> [Episode] {
        var query = "episodeStatus == \(DownloadStatus.downloaded.rawValue) AND playingStatus == \(playbackStatus.rawValue)"
        if !includeStarred {
            query += " AND keepEpisode == 0"
        }

        return DataManager.shared.findEpisodesWhere(customWhere: query, arguments: nil)
    }

    private class func allBufferedEpisodes() -> [Episode] {
        let query = "episodeStatus == \(DownloadStatus.downloadedForStreaming.rawValue) ORDER BY lastPlaybackInteractionDate DESC"

        return DataManager.shared.findEpisodesWhere(customWhere: query, arguments: nil)
    }

    private class func deleteFiles(for episode: BaseEpisode) {
        let downloadManager = DownloadManager.shared
        let fileManager = FileManager.default

        // remove the download file
        do {
            try fileManager.removeItem(atPath: downloadManager.path(for: episode))
        } catch {}

        // remove any cached bufferring file
        do {
            try fileManager.removeItem(atPath: downloadManager.streamingBufferPath(for: episode))
        } catch {}

        // and any temporary file in case that exists too
        do {
            try fileManager.removeItem(atPath: downloadManager.tempPath(for: episode))
        } catch {}

        #if !os(watchOS) && !APPCLIP && !os(tvOS)
        // and the fingerprint files saved next to them
        FingerprintTimingManager.removeFiles(for: episode)
        #endif
    }

    class func removeDownload(for episodes: [BaseEpisode]) {
        var episodesToRemoveFromQueue = episodes
        if let currentEpisode = PlaybackManager.shared.currentEpisode, let index = episodes.firstIndex(where: { $0.uuid == currentEpisode.uuid }) {
            PlaybackManager.shared.removeIfPlayingOrQueued(episode: currentEpisode, fireNotification: true, saveCurrentEpisode: true)
            episodesToRemoveFromQueue.remove(at: index)
        }
        let uuids = episodesToRemoveFromQueue.map(\.uuid)
        PlaybackManager.shared.bulkRemoveQueued(uuids: uuids)
        var userEpisodeUuidsToDelete = [String]()
        var episodesToMarkAsNotDownloaded = [BaseEpisode]()
        for episode in episodes {
            deleteFiles(for: episode)
            if let userEpisode = episode as? UserEpisode, !userEpisode.uploaded() {
                userEpisodeUuidsToDelete.append(userEpisode.uuid)
            } else {
                episodesToMarkAsNotDownloaded.append(episode)
            }
        }

        // If user episodes are only downloaded on this device delete them
        DataManager.shared.deleteUserEpisodes(userEpisodeUuids: userEpisodeUuidsToDelete)
        DataManager.shared.bulkUserFileDelete(baseEpisodes: episodesToMarkAsNotDownloaded)
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.manyEpisodesChanged)

        analyticsHelper.bulkDeleteDownloadedEpisodes(count: episodesToRemoveFromQueue.count)
    }
}
