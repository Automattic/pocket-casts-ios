import Foundation
import PocketCastsDataModel
import PocketCastsUtils
import UIKit
#if os(watchOS)
    import WatchKit
#endif

public class RefreshManager {
    public static let shared = RefreshManager()

    lazy var refreshQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1

        return queue
    }()

    // the watch has less resources than a phone, so be a bit more aggressive about not refreshing constantly
    #if os(watchOS)
        private static let minTimeBetweenRefreshes = 1.minute
    #else
        private static let minTimeBetweenRefreshes = 15.seconds
    #endif

    public func syncUpNext() {
        if !SyncManager.isUserLoggedIn() { return }

        // if the user has an active subscription, there might be custom episodes in their Up Next, so grab those first
        if SubscriptionHelper.hasActiveSubscription() {
            refreshQueue.addOperation(RetrieveCustomFilesTask())
        }
        refreshQueue.addOperation(UpNextSyncTask())
    }


    /// Updates a podcast and all the associated information.
    ///
    /// Note that this will force all the episodes to be updated.
    /// - Parameter podcast: a `Podcast` object
    public func refresh(podcast: Podcast, from episodeUuid: String) {
        podcast.forceRefreshEpisodeFrom = episodeUuid
        refresh(podcasts: [podcast]) {
            if SyncManager.isUserLoggedIn() {
                guard let episodes = ApiServerHandler.shared.retrieveEpisodeTaskSynchronouusly(podcastUuid: podcast.uuid) else { return }

                DataManager.shared.saveBulkEpisodeSyncInfo(episodes: DataConverter.convert(syncInfoEpisodes: episodes))
                podcast.forceRefreshEpisodeFrom = nil
            }
        }
    }

    public func refresh(podcast: Podcast, from episodeUuid: String) async {
        podcast.forceRefreshEpisodeFrom = episodeUuid
        await withCheckedContinuation { continuation in
            refresh(podcasts: [podcast]) {
                if SyncManager.isUserLoggedIn() {
                    guard let episodes = ApiServerHandler.shared.retrieveEpisodeTaskSynchronouusly(podcastUuid: podcast.uuid) else { return }

                    DataManager.shared.saveBulkEpisodeSyncInfo(episodes: DataConverter.convert(syncInfoEpisodes: episodes))
                    podcast.forceRefreshEpisodeFrom = nil
                }
                continuation.resume()
            }
        }
    }

    public func refreshPodcasts(forceEvenIfRefreshedRecently: Bool = false, isUserInitiated: Bool = false) {
        if !forceEvenIfRefreshedRecently {
            if let lastRefreshStartTime = ServerSettings.lastRefreshStartTime(), fabs(lastRefreshStartTime.timeIntervalSinceNow) < RefreshManager.minTimeBetweenRefreshes, !(isUserInitiated && hasFailed(since: lastRefreshStartTime)) {
                // if it's been less than minTimeBetweenRefreshes since our last refresh, don't do another one. Effectively throttling user refreshes a little bit
                FileLog.shared.addMessage("Refresh - Throttled")
                DispatchQueue.global().async {
                    Thread.sleep(forTimeInterval: 1.second)
                    ServerNotificationsHelper.shared.firePodcastsUpdated()
                    NotificationCenter.default.post(name: ServerNotifications.podcastRefreshThrottled, object: nil)
                }

                return
            }
        }

        refresh(podcasts: DataManager.shared.allPodcasts(includeUnsubscribed: false))
    }

    private func hasFailed(since date: Date) -> Bool {
        guard let lastFailureTime = ServerSettings.lastRefreshFailureTime() else { return false }
        return lastFailureTime > date
    }

    #if !os(watchOS)
    private func refresh(podcasts: [Podcast], completion: (() -> Void)? = nil) {
        UserDefaults.standard.set(Date(), forKey: ServerConstants.UserDefaults.lastRefreshStartTime)

        DispatchQueue.global().async { [weak self] in
            MainServerHandler.shared.refresh(podcasts: podcasts) { [weak self] refreshResponse in
                guard let self else { return }

                self.processPodcastRefreshResponse(refreshResponse) { _ in
                    completion?()
                }
            }
        }
    }
    #endif

    #if os(watchOS)
    // Watch OS 10 has a very very very weird issue that happened after using Xcode 16:
    // if the refresh call uses a [weak self] the system kills the app.
    // I'm not entirely sure why that happens but removing the weak part fixes the issue.
    // We can safely remove this method once we remove support to watchOS 10.
    private func refresh(podcasts: [Podcast], completion: (() -> Void)? = nil) {
        UserDefaults.standard.set(Date(), forKey: ServerConstants.UserDefaults.lastRefreshStartTime)

        DispatchQueue.global().async { [self] in
            let watchOsMajorVersion = WKInterfaceDevice.current().systemVersion.split(separator: ".")[safe: 0]

            if watchOsMajorVersion == "10" {
                // Let's not use [weak self] so the app is not killed
                MainServerHandler.shared.refresh(podcasts: podcasts) { refreshResponse in
                    self.processPodcastRefreshResponse(refreshResponse) { _ in
                        completion?()
                    }
                }

                return
            }

            MainServerHandler.shared.refresh(podcasts: podcasts) { [weak self] refreshResponse in
                guard let self else { return }

                self.processPodcastRefreshResponse(refreshResponse) { _ in
                    completion?()
                }
            }
        }
    }
    #endif

    public func refreshPodcasts(completion: @escaping (RefreshFetchResult) -> Void) {
        DispatchQueue.global().async { [weak self] in
            let podcasts = DataManager.shared.allPodcasts(includeUnsubscribed: false)
            MainServerHandler.shared.refresh(podcasts: podcasts) { [weak self] refreshResponse in
                guard let self else { return }

                self.processPodcastRefreshResponse(refreshResponse, completion: completion)
            }
        }
    }

    public func cancelAllRefreshes() {
        refreshQueue.cancelAllOperations()
    }

    private func processPodcastRefreshResponse(_ refreshResponse: PodcastRefreshResponse?, completion: ((RefreshFetchResult) -> Void)?) {
        guard let response = refreshResponse, response.success() else {
            FileLog.shared.addMessage("Podcast refresh failed with message: \(refreshResponse?.message ?? "none"). See previous log for more details.")
            ServerNotificationsHelper.shared.firePodcastRefreshFailed()
            completion?(.failed)

            return
        }

        if let result = response.result {
            let refreshOperation = RefreshOperation(result: result, completionHandler: completion)
            refreshQueue.addOperation(refreshOperation)
        }
    }
}
