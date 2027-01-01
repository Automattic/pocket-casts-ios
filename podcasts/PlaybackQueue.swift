import Foundation
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils

final class PlaybackQueue {
    // we get asked for this a lot, so might as well cache it
    private(set) var currentEpisode: BaseEpisode? {
        get { cachedCurrentEpisode.withLock { $0 } }
        set { cachedCurrentEpisode.withLock { $0 = newValue } }
    }

    private let cachedCurrentEpisode = Mutex<BaseEpisode?>(nil)

    private let syncTimer = UpNextSyncTimer { RefreshManager.shared.syncUpNext() }

    private let dataManager: DataManager

    init(dataManager: DataManager = .shared) {
        self.dataManager = dataManager
    }

    // MARK: - User Interaction Tracking

    func recordUpNextUserInteraction(at date: Date = Date()) {
        syncTimer.recordUserInteraction(at: date)
    }

    func recentUserInteraction(now: Date = Date()) -> Bool {
        syncTimer.remainingInteractionDelay(now: now) != nil
    }

    // MARK: - Editing

    func remove(episode: BaseEpisode, fireNotification: Bool) {
        remove(uuid: episode.uuid, fireNotification: fireNotification)
    }

    func remove(uuid: String, fireNotification: Bool) {
        guard let episodeToRemove = dataManager.findUpNextEpisode(uuid: uuid) else { return }

        FileLog.shared.addMessage("PlaybackQueue: removing \(episodeToRemove.title) episode")
        dataManager.delete(upNextEpisode: episodeToRemove)
        if SyncManager.isUserLoggedIn() {
            dataManager.saveUpNextRemove(episodeUuid: uuid)
            SyncManager.syncReason = .remove
            startSyncTimer()
        }

        refreshAppFiring(notificationName: fireNotification ? Constants.Notifications.upNextEpisodeRemoved : nil, notificationObject: uuid)
    }

    func removeTopEpisode(fireNotification: Bool) {
        guard let currentEpisode else { return }

        FileLog.shared.addMessage("Remove Top Episode \(currentEpisode.title ?? "Untitled")")
        remove(episode: currentEpisode, fireNotification: fireNotification)
    }

    func add(episode: BaseEpisode, fireNotification: Bool, partOfBulkAdd: Bool = false, toTop: Bool = false) {
        if var existingEpisode = dataManager.findUpNextEpisode(uuid: episode.uuid) {
            existingEpisode.episodePosition = dataManager.positionForUpNextEpisode(bottomOfList: !toTop)
            dataManager.save(upNextEpisode: existingEpisode)
        } else {
            resetAutoDownloadExemption(for: episode)

            let newEpisode = makeUpNextEpisode(for: episode, position: dataManager.positionForUpNextEpisode(bottomOfList: !toTop))
            dataManager.save(upNextEpisode: newEpisode)
        }

        if !partOfBulkAdd, SyncManager.isUserLoggedIn() {
            if toTop {
                dataManager.saveUpNextAddToTop(episodeUuid: episode.uuid)
            } else {
                dataManager.saveUpNextAddToBottom(episodeUuid: episode.uuid)
            }

            SyncManager.syncReason = .add
            startSyncTimer()
        }

        // don't update until this bulk operation is complete
        if partOfBulkAdd { return }

        FileLog.shared.addMessage("PlaybackQueue: added single episode \(episode.title ?? "Untitled")")

        let notificationName = fireNotification ? Constants.Notifications.upNextEpisodeAdded : nil
        refreshAppFiring(notificationName: notificationName, notificationObject: episode.uuid, notificationUserInfo: [Constants.Notifications.upNextEpisodeAddedToTopKey: toTop])
    }

    func bulkOperationDidComplete() {
        saveReplaceIfRequired()

        FileLog.shared.addMessage("PlaybackQueue: finished bulk add")

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func bulkDelete(uuids: [String]) {
        let syncChanges = SyncManager.isUserLoggedIn()
        guard dataManager.deleteAllUpNextEpisodesIn(uuids: uuids, syncChanges: syncChanges) else { return }

        if syncChanges { SyncManager.syncReason = .remove }
        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func bulkAdd(_ episodes: [BaseEpisode], toTop: Bool = false) {
        let topPosition = dataManager.positionForUpNextEpisode(bottomOfList: !toTop)
        var upNextEpisodes = [UpNextEpisode]()
        for (index, episode) in episodes.enumerated() {
            if var existingEpisode = dataManager.findUpNextEpisode(uuid: episode.uuid) {
                existingEpisode.episodePosition = topPosition + Int32(index)
                upNextEpisodes.append(existingEpisode)
            } else {
                resetAutoDownloadExemption(for: episode)

                let newEpisode = makeUpNextEpisode(for: episode, position: topPosition + Int32(index))
                upNextEpisodes.append(newEpisode)
            }
        }
        dataManager.save(upNextEpisodes: upNextEpisodes)

        bulkOperationDidComplete()
    }

    func bulkMove(_ upNextEpisodes: [UpNextEpisode], toTop: Bool) {
        let firstIndex = dataManager.positionForUpNextEpisode(bottomOfList: !toTop)
        var upNextEpisodes = upNextEpisodes
        for index in upNextEpisodes.indices {
            upNextEpisodes[index].episodePosition = Int32(index) + firstIndex
        }

        dataManager.save(upNextEpisodes: upNextEpisodes)

        bulkOperationDidComplete()
    }

    func persistLocalCopyAsReplace() {
        saveReplaceIfRequired()
        startSyncTimer()
    }

    func pushNewCurrentlyPlaying(episode: BaseEpisode) {
        if let existingEpisode = dataManager.findUpNextEpisode(uuid: episode.uuid) {
            dataManager.moveUpNextEpisode(from: Int(existingEpisode.episodePosition), to: 0)
        } else {
            resetAutoDownloadExemption(for: episode)

            let newEpisode = makeUpNextEpisode(for: episode, position: -1)
            dataManager.save(upNextEpisode: newEpisode)
        }

        if SyncManager.isUserLoggedIn() {
            dataManager.saveUpNextAddNowPlaying(episodeUuid: episode.uuid)
            startSyncTimer()
        }

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func moveEpisode(from: Int, to: Int) {
        // externally to the rest of the app, the now playing episode isn't in up next, so we need to increment these indexes
        dataManager.moveUpNextEpisode(from: from + 1, to: to + 1)

        saveReplaceIfRequired()

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    /// Reorders the Up Next queue to match `sortedEpisodes` (the queued episodes excluding now playing, which stays pinned at the top).
    func reorderUpNext(sortedEpisodes: [BaseEpisode]) {
        guard sortedEpisodes.count > 1 else { return }

        // Up Next playlist entries, excluding the now playing episode at index 0.
        var remaining = Array(dataManager.allUpNextPlaylistEpisodes().dropFirst())
        var ordered = [UpNextEpisode]()

        // Match the sorted episodes back to their playlist entries...
        for episode in sortedEpisodes {
            if let index = remaining.firstIndex(where: { $0.episodeUuid == episode.uuid }) {
                ordered.append(remaining.remove(at: index))
            }
        }
        // ...and keep any entries without metadata (e.g. not-yet-synced episodes) at the bottom.
        ordered.append(contentsOf: remaining)

        for index in ordered.indices {
            // position 0 is the now playing episode, so the queue starts at 1
            ordered[index].episodePosition = Int32(index + 1)
        }
        dataManager.save(upNextEpisodes: ordered)

        saveReplaceIfRequired()

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func insert(episode: BaseEpisode, position: Int) {
        if contains(episode: episode) {
            move(episode: episode, to: position)
            return
        }

        resetAutoDownloadExemption(for: episode)

        let newEpisode = makeUpNextEpisode(for: episode, position: Int32(position + 1))
        dataManager.save(upNextEpisode: newEpisode)
        saveReplaceIfRequired()

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func move(episode: BaseEpisode, to: Int, fireNotification: Bool = true) {
        guard let episodeToMove = dataManager.findUpNextEpisode(uuid: episode.uuid) else { return }

        // externally to the rest of the app, the now playing episode isn't in up next, so we need to increment this index
        dataManager.moveUpNextEpisode(from: Int(episodeToMove.episodePosition), to: to + 1)

        saveReplaceIfRequired()

        refreshAppFiring(notificationName: fireNotification ? Constants.Notifications.upNextQueueChanged : nil)
    }

    func overrideAllEpisodesWith(episode: BaseEpisode) {
        FileLog.shared.addMessage("PlaybackQueue: overrideAllEpisodesWith with \(episode.title ?? "Untitled")")

        let upNext = dataManager.allUpNextEpisodes()
        let shouldRemoveInsteadOfReplace = FeatureFlag.avoidReplaceOnEpisodeSwap.enabled && upNext.count == 1

        if shouldRemoveInsteadOfReplace, let episode = upNext.first {
            remove(episode: episode, fireNotification: false)
        }

        dataManager.deleteAllUpNextEpisodes()
        if !shouldRemoveInsteadOfReplace {
            if FeatureFlag.replaceSpecificEpisode.enabled {
                saveReplaceIfRequired(episodeList: [episode.uuid])
            } else {
                saveReplaceIfRequired()
            }
        }

        pushNewCurrentlyPlaying(episode: episode)
    }

    func removeAllEpisodes() {
        dataManager.snapshotUpNext()

        FileLog.shared.addMessage("PlaybackQueue: removeAllEpisodes called, clearing list")

        dataManager.deleteAllUpNextEpisodes()

        currentEpisode = nil
        saveReplaceIfRequired()

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.upNextQueueChanged)
    }

    func clearUpNextList() {
        guard let currentEpisode else { return }

        dataManager.snapshotUpNext()

        dataManager.deleteAllUpNextEpisodesExcept(episodeUuid: currentEpisode.uuid)
        FileLog.shared.addMessage("PlaybackQueue: clearUpNextList called, clearing list")

        saveReplaceIfRequired()

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.upNextQueueChanged)
    }

    func refreshList(checkForAutoDownload: Bool) {
        cacheCurrentEpisode()
        updateUpNextInfo()

        #if !APPCLIP
        if checkForAutoDownload {
            checkAllForAutoDownload()
        }
        #endif
    }

    func updateUpNextInfo() {
        #if !os(watchOS) && !APPCLIP && !os(tvOS)
            WidgetHelper.shared.updateSharedUpNext()
        #endif
    }

    func nowPlayingEpisodeChanged() {
        cacheCurrentEpisode()
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.currentlyPlayingEpisodeUpdated)
    }

    // MARK: - Querying

    func contains(episode: BaseEpisode) -> Bool {
        contains(episodeUuid: episode.uuid)
    }

    func contains(episodeUuid: String) -> Bool {
        dataManager.upNextPlayListContains(episodeUuid: episodeUuid)
    }

    func allEpisodes(includeNowPlaying: Bool = true) -> [BaseEpisode] {
        let episodes = dataManager.allUpNextEpisodes()
        return includeNowPlaying ? episodes : Array(episodes.dropFirst())
    }

    /// The queued episodes, excluding now playing, with only their `uuid` populated.
    var allEpisodeUuids: [BaseEpisode] {
        Array(dataManager.allUpNextEpisodeUuids().dropFirst())
    }

    var upNextCount: Int {
        // the data manager counts the current episode, so we remove it here, since we don't expose that info to the rest of the app
        max(0, dataManager.upNextEpisodeCount - 1)
    }

    func episodeAt(index: Int) -> BaseEpisode? {
        let actualIndex = index + 1 // the rest of the app doesn't treat the current episode as being at position 0
        if actualIndex < 0 { return nil }

        if let episode = dataManager.episodeInUpNextAt(index: actualIndex) {
            return episode
        }

        guard let upNextEpisode = dataManager.upNextEpisodeAt(index: actualIndex) else { return nil }

        let missingEpisode = UserEpisode()
        missingEpisode.title = upNextEpisode.title
        missingEpisode.uuid = upNextEpisode.episodeUuid
        missingEpisode.uploadStatus = UploadStatus.missing.rawValue
        missingEpisode.imageColor = 1

        return missingEpisode
    }

    func upNextTotalDuration(includePlayingEpisode: Bool) -> TimeInterval {
        allEpisodes(includeNowPlaying: includePlayingEpisode)
            .reduce(0) { $0 + $1.duration - $1.playedUpTo }
    }

    // MARK: - Persistence

    func loadPersistedQueue() {
        cacheCurrentEpisode()
    }

    // MARK: - Private Helpers

    private func makeUpNextEpisode(for episode: BaseEpisode, position: Int32) -> UpNextEpisode {
        var upNextEpisode = UpNextEpisode()
        upNextEpisode.episodeUuid = episode.uuid
        upNextEpisode.episodePosition = position
        upNextEpisode.title = episode.displayableTitle
        upNextEpisode.podcastUuid = episode.parentIdentifier
        return upNextEpisode
    }

    /// An episode that joins Up Next can be auto downloaded again, even if the user removed its download before
    private func resetAutoDownloadExemption(for episode: BaseEpisode) {
        guard episode.isExemptFromAutoDownload else { return }

        dataManager.saveEpisode(autoDownloadStatus: .notSpecified, episode: episode)
    }

    #if !APPCLIP
    private func checkAllForAutoDownload() {
        if !Settings.downloadUpNextEpisodes { return }

        DispatchQueue.global().async { [weak self] in
            guard let self else { return }
            for episode in allEpisodes() {
                autoDownloadIfRequired(episode: episode)
            }
        }
    }

    private func autoDownloadIfRequired(episode: BaseEpisode) {
        // Don't bring back a download the user removed or cancelled while the episode was in Up Next
        if episode.isExemptFromAutoDownload { return }

        // HLS is streamed directly and never cached, so downloading it in parallel would just
        // interrupt the stream once the download completes. Skip it. See DownloadManager.downloadParallelToStream.
        if EpisodeManager.hasHLSStream(episode) { return }

        if !Settings.downloadUpNextEpisodes || episode.queued() || episode.downloaded(pathFinder: DownloadManager.shared) { return }

        if Settings.autoDownloadMobileDataAllowed() || NetworkUtils.shared.isConnectedToUnexpensiveConnection() {
            DownloadManager.shared.addToQueue(episodeUuid: episode.uuid, autoDownloadStatus: .autoDownloaded)
        } else {
            DownloadManager.shared.queueForLaterDownload(episodeUuid: episode.uuid, fireNotification: true, autoDownloadStatus: .autoDownloaded)
        }
    }
    #endif

    private func cacheCurrentEpisode() {
        currentEpisode = episodeAt(index: -1)
    }

    private func refreshAppFiring(notificationName: Notification.Name?, notificationObject: Any? = nil, notificationUserInfo: [AnyHashable: Any]? = nil) {
        refreshList(checkForAutoDownload: true)

        if let name = notificationName {
            NotificationCenter.postOnMainThread(notification: name, object: notificationObject, userInfo: notificationUserInfo)
        }

        startSyncTimer()
    }

    private func saveReplaceIfRequired(episodeList: [String]? = nil) {
        if !SyncManager.isUserLoggedIn() { return }

        let episodeUuids = episodeList ?? dataManager.allUpNextPlaylistEpisodes().map(\.episodeUuid)

        FileLog.shared.addMessage("PlaybackQueue: Saving replace of \(upNextCount) with \(episodeUuids.count) episodes")

        dataManager.saveReplace(episodeList: episodeUuids)

        SyncManager.syncReason = .replace

        startSyncTimer()
    }

    // MARK: - Sync Timer

    private func startSyncTimer() {
        syncTimer.start()
    }
}
