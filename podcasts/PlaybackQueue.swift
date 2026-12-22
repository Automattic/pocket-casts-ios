import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import UIKit

class PlaybackQueue: NSObject {
    // we get asked for this a lot, so might as well cache it
    private var topEpisode: BaseEpisode? {
        get { cachedTopEpisode.withLock { $0 } }
        set { cachedTopEpisode.withLock { $0 = newValue } }
    }

    private let cachedTopEpisode = Mutex<BaseEpisode?>(nil)

    private let syncTimer = UpNextSyncTimer { RefreshManager.shared.syncUpNext() }

    private let dataManager: DataManager

    init(dataManager: DataManager = .shared) {
        self.dataManager = dataManager
        super.init()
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
        guard let episodeToRemove = dataManager.findPlaylistEpisode(uuid: episode.uuid) else { return }

        FileLog.shared.addMessage("PlaybackQueue: removing \(episode.title ?? "Untitled") episode")
        dataManager.delete(playlistEpisode: episodeToRemove)
        if SyncManager.isUserLoggedIn() {
            dataManager.saveUpNextRemove(episodeUuid: episode.uuid)
            SyncManager.syncReason = .remove
            startSyncTimer()
        }

        refreshAppFiring(notificationName: fireNotification ? Constants.Notifications.upNextEpisodeRemoved : nil, notificationObject: episode.uuid)
    }

    func remove(uuid: String, fireNotification: Bool) {
        guard let episodeToRemove = dataManager.findPlaylistEpisode(uuid: uuid) else { return }

        FileLog.shared.addMessage("PlaybackQueue: removing \(episodeToRemove.title) episode")
        dataManager.delete(playlistEpisode: episodeToRemove)
        if SyncManager.isUserLoggedIn() {
            dataManager.saveUpNextRemove(episodeUuid: uuid)
            SyncManager.syncReason = .remove
            startSyncTimer()
        }

        refreshAppFiring(notificationName: fireNotification ? Constants.Notifications.upNextEpisodeRemoved : nil, notificationObject: uuid)
    }

    func removeTopEpisode(fireNotification: Bool) {
        guard let topEpisode else { return }

        FileLog.shared.addMessage("Remove Top Episode \(topEpisode.title ?? "Untitled")")
        remove(episode: topEpisode, fireNotification: fireNotification)
    }

    func add(episode: BaseEpisode, fireNotification: Bool, partOfBulkAdd: Bool = false, toTop: Bool = false) {
        if let existingEpisode = dataManager.findPlaylistEpisode(uuid: episode.uuid) {
            existingEpisode.episodePosition = dataManager.positionForPlaylistEpisode(bottomOfList: !toTop)
            dataManager.save(playlistEpisode: existingEpisode)
        } else {
            resetAutoDownloadExemption(for: episode)

            let newEpisode = PlaylistEpisode()
            newEpisode.episodeUuid = episode.uuid
            newEpisode.episodePosition = dataManager.positionForPlaylistEpisode(bottomOfList: !toTop)
            newEpisode.title = episode.displayableTitle()
            newEpisode.podcastUuid = episode.parentIdentifier()

            dataManager.save(playlistEpisode: newEpisode)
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
        dataManager.deleteAllUpNextEpisodesIn(uuids: uuids)
        saveReplaceIfRequired()
        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func bulkAdd(_ episodes: [BaseEpisode], toTop: Bool = false) {
        let topPosition = dataManager.positionForPlaylistEpisode(bottomOfList: !toTop)
        var playlistEpisodes = [PlaylistEpisode]()
        for (index, episode) in episodes.enumerated() {
            if let existingEpisode = dataManager.findPlaylistEpisode(uuid: episode.uuid) {
                existingEpisode.episodePosition = topPosition + Int32(index)
                playlistEpisodes.append(existingEpisode)
            } else {
                resetAutoDownloadExemption(for: episode)

                let newEpisode = PlaylistEpisode()
                newEpisode.episodeUuid = episode.uuid
                newEpisode.episodePosition = topPosition + Int32(index)
                newEpisode.title = episode.displayableTitle()
                newEpisode.podcastUuid = episode.parentIdentifier()
                playlistEpisodes.append(newEpisode)
            }
        }
        dataManager.save(playlistEpisodes: playlistEpisodes)

        bulkOperationDidComplete()
    }

    func bulkMove(_ playlistEpisodes: [PlaylistEpisode], toTop: Bool) {
        let firstIndex = dataManager.positionForPlaylistEpisode(bottomOfList: !toTop)
        for (index, playlistEpisode) in playlistEpisodes.enumerated() {
            playlistEpisode.episodePosition = Int32(index) + firstIndex
        }

        dataManager.save(playlistEpisodes: playlistEpisodes)

        bulkOperationDidComplete()
    }

    func persistLocalCopyAsReplace() {
        saveReplaceIfRequired()
        startSyncTimer()
    }

    func pushNewCurrentlyPlaying(episode: BaseEpisode) {
        if let existingEpisode = dataManager.findPlaylistEpisode(uuid: episode.uuid) {
            dataManager.movePlaylistEpisode(from: Int(existingEpisode.episodePosition), to: 0)
        } else {
            resetAutoDownloadExemption(for: episode)

            let newEpisode = PlaylistEpisode()
            newEpisode.episodeUuid = episode.uuid
            newEpisode.episodePosition = -1
            newEpisode.title = episode.displayableTitle()
            newEpisode.podcastUuid = episode.parentIdentifier()

            dataManager.save(playlistEpisode: newEpisode)
            dataManager.movePlaylistEpisode(from: -1, to: 0)
        }

        if SyncManager.isUserLoggedIn() {
            dataManager.saveUpNextAddNowPlaying(episodeUuid: episode.uuid)
            startSyncTimer()
        }

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func moveEpisode(from: Int, to: Int) {
        // externally to the rest of the app, the now playing episode isn't in up next, so we need to increment these indexes
        dataManager.movePlaylistEpisode(from: from + 1, to: to + 1)

        saveReplaceIfRequired()

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    /// Reorders the Up Next queue to match `sortedEpisodes` (the queued episodes excluding now playing, which stays pinned at the top).
    func reorderUpNext(sortedEpisodes: [BaseEpisode]) {
        guard sortedEpisodes.count > 1 else { return }

        // Up Next playlist entries, excluding the now playing episode at index 0.
        var remaining = Array(dataManager.allUpNextPlaylistEpisodes().dropFirst())
        var ordered = [PlaylistEpisode]()

        // Match the sorted episodes back to their playlist entries...
        for episode in sortedEpisodes {
            if let index = remaining.firstIndex(where: { $0.episodeUuid == episode.uuid }) {
                ordered.append(remaining.remove(at: index))
            }
        }
        // ...and keep any entries without metadata (e.g. not-yet-synced episodes) at the bottom.
        ordered.append(contentsOf: remaining)

        for (index, playlistEpisode) in ordered.enumerated() {
            // position 0 is the now playing episode, so the queue starts at 1
            playlistEpisode.episodePosition = Int32(index + 1)
        }
        dataManager.save(playlistEpisodes: ordered)

        saveReplaceIfRequired()

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func insert(episode: BaseEpisode, position: Int) {
        if contains(episode: episode) {
            move(episode: episode, to: position)
            return
        }

        resetAutoDownloadExemption(for: episode)

        let newEpisode = PlaylistEpisode()
        newEpisode.episodeUuid = episode.uuid
        newEpisode.episodePosition = Int32(position + 1)
        newEpisode.title = episode.displayableTitle()
        newEpisode.podcastUuid = episode.parentIdentifier()

        dataManager.save(playlistEpisode: newEpisode)
        saveReplaceIfRequired()

        refreshAppFiring(notificationName: Constants.Notifications.upNextQueueChanged)
    }

    func move(episode: BaseEpisode, to: Int, fireNotification: Bool = true) {
        guard let episodeToMove = dataManager.findPlaylistEpisode(uuid: episode.uuid) else { return }

        // externally to the rest of the app, the now playing episode isn't in up next, so we need to increment this index
        dataManager.movePlaylistEpisode(from: Int(episodeToMove.episodePosition), to: to + 1)

        saveReplaceIfRequired()

        refreshAppFiring(notificationName: fireNotification ? Constants.Notifications.upNextQueueChanged : nil)
    }

    func overrideAllEpisodesWith(episode: BaseEpisode) {
        FileLog.shared.addMessage("PlaybackQueue: overrideAllEpisodesWith with \(episode.title ?? "Untitled")")

        let upNext = dataManager.allUpNextEpisodes()
        let shouldRemoveInsteadOfReplace = FeatureFlag.avoidReplaceOnEpisodeSwap.enabled && upNext.count == 1

        if shouldRemoveInsteadOfReplace {
            if let episode = upNext.first {
                remove(episode: episode, fireNotification: false)
            }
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

        topEpisode = nil
        saveReplaceIfRequired()

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.upNextQueueChanged)
    }

    func clearUpNextList() {
        guard let topEpisode else { return }

        dataManager.snapshotUpNext()

        dataManager.deleteAllUpNextEpisodesExcept(episodeUuid: topEpisode.uuid)
        FileLog.shared.addMessage("PlaybackQueue: clearUpNextList called, clearing list")

        saveReplaceIfRequired()

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.upNextQueueChanged)
    }

    func refreshList(checkForAutoDownload: Bool) {
        cacheTopEpisode()
        updateUpNextInfo()

        #if !APPCLIP
        if checkForAutoDownload {
            checkAllForAutoDownload()
        }
        #endif
    }

    func nowPlayingEpisodeChanged() {
        cacheTopEpisode()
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
        if includeNowPlaying { return dataManager.allUpNextEpisodes() }

        var episodes = dataManager.allUpNextEpisodes()
        if episodes.isEmpty { return episodes }

        episodes.removeFirst()

        return episodes
    }

    func allEpisodeUuids() -> [BaseEpisode] {
        var episodes = dataManager.allUpNextEpisodeUuids()
        if episodes.isEmpty { return episodes }

        episodes.removeFirst()

        return episodes
    }

    func currentEpisode() -> BaseEpisode? {
        topEpisode
    }

    func upNextCount() -> Int {
        // the data manager counts the current episode, so we remove it here, since we don't expose that info to the rest of the app
        max(0, dataManager.playlistEpisodeCount() - 1)
    }

    func episodeAt(index: Int) -> BaseEpisode? {
        let actualIndex = index + 1 // the rest of the app doesn't treat the current episode as being at position 0
        if actualIndex < 0 { return nil }

        if let episode = dataManager.episodeInUpNextAt(index: actualIndex) {
            return episode
        }

        guard let playlistEpisode = dataManager.playlistEpisodeAt(index: actualIndex) else { return nil }

        let missingEpisode = UserEpisode()
        missingEpisode.title = playlistEpisode.title
        missingEpisode.uuid = playlistEpisode.episodeUuid
        missingEpisode.uploadStatus = UploadStatus.missing.rawValue
        missingEpisode.imageColor = 1

        return missingEpisode
    }

    func upNextTotalDuration(includePlayingEpisode: Bool) -> TimeInterval {
        let episodes = allEpisodes(includeNowPlaying: includePlayingEpisode)

        return episodes.map { $0.duration - $0.playedUpTo }.reduce(0, +)
    }

    // MARK: - Persistence

    func loadPersistedQueue() {
        cacheTopEpisode()
    }

    // MARK: - Private Helpers

    func updateUpNextInfo() {
        #if !os(watchOS) && !APPCLIP && !os(tvOS)
            WidgetHelper.shared.updateSharedUpNext()
        #endif
    }

    /// An episode that joins Up Next can be auto downloaded again, even if the user removed its download before
    private func resetAutoDownloadExemption(for episode: BaseEpisode) {
        guard episode.exemptFromAutoDownload() else { return }

        dataManager.saveEpisode(autoDownloadStatus: .notSpecified, episode: episode)
    }

    #if !APPCLIP
    private func checkAllForAutoDownload() {
        if !Settings.downloadUpNextEpisodes { return }

        DispatchQueue.global().async { [weak self] in
            guard let self else { return }
            let episodes = self.allEpisodes(includeNowPlaying: true)
            for episode in episodes {
                self.autoDownloadIfRequired(episode: episode)
            }
        }
    }

    private func autoDownloadIfRequired(episode: BaseEpisode) {
        // Don't bring back a download the user removed or cancelled while the episode was in Up Next
        if episode.exemptFromAutoDownload() { return }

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

    private func cacheTopEpisode() {
        topEpisode = episodeAt(index: -1)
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

        var episodeUuids = [String]()
        if let episodeList {
            episodeUuids = episodeList
        } else {
            for playlistEpisode in dataManager.allUpNextPlaylistEpisodes() {
                episodeUuids.append(playlistEpisode.episodeUuid)
            }
        }

        FileLog.shared.addMessage("PlaybackQueue: Saving replace of \(upNextCount()) with \(episodeUuids.count) episodes")

        dataManager.saveReplace(episodeList: episodeUuids)

        SyncManager.syncReason = .replace

        startSyncTimer()
    }

    // MARK: - Sync Timer

    private func startSyncTimer() {
        syncTimer.start()
    }
}

/// Runs an Up Next sync once the changes to the queue settle. Safe to use from any thread.
final class UpNextSyncTimer: Sendable {
    private let delay: TimeInterval
    private let interactionGracePeriod: TimeInterval
    private let sync: @MainActor @Sendable () -> Void

    private let task = Mutex<Task<Void, Never>?>(nil)
    private let lastUserInteractionTime = Mutex<Date?>(nil)

    init(delay: TimeInterval = 5, interactionGracePeriod: TimeInterval = 10, sync: @escaping @MainActor @Sendable () -> Void) {
        self.delay = delay
        self.interactionGracePeriod = interactionGracePeriod
        self.sync = sync
    }

    /// Schedules a sync, replacing the one that's already waiting.
    func start() {
        let newTask = Task { @MainActor in
            do {
                try await wait(for: delay)
                while let remainingDelay = remainingInteractionDelay() {
                    FileLog.shared.addMessage("PlaybackQueue: Delaying Up Next sync for \(Int(remainingDelay.rounded(.up))) seconds due to recent interaction")
                    try await wait(for: remainingDelay)
                }
                sync()
            } catch {}
        }

        let previousTask = task.withLock { task in
            defer { task = newTask }
            return task
        }
        previousTask?.cancel()
    }

    func recordUserInteraction(at date: Date) {
        lastUserInteractionTime.value = date
    }

    func remainingInteractionDelay(now: Date = Date()) -> TimeInterval? {
        guard let lastUserInteractionTime = lastUserInteractionTime.value else { return nil }

        let remaining = interactionGracePeriod - now.timeIntervalSince(lastUserInteractionTime)
        return remaining > 0 ? remaining : nil
    }

    @MainActor
    private func wait(for delay: TimeInterval) async throws {
        try await Task.sleep(for: .seconds(delay), clock: .suspending)
        try Task.checkCancellation()
    }
}
