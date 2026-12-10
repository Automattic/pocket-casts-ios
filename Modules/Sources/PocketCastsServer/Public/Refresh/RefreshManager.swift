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

    private let libraryRefresh = RefreshCoalescer { completion in
        DispatchQueue.global().async {
            let startDate = Date()
            let podcasts = DataManager.shared.allPodcasts(includeUnsubscribed: false)
            RefreshManager.shared.refresh(podcasts: podcasts) { result in
                if result != .failed {
                    PushRefreshPolicy().recordRefresh(startedAt: startDate)
                }
                completion(result)
            }
        }
    }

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
        markRefreshStarted()
        refresh(podcasts: [podcast]) { _ in
            if SyncManager.isUserLoggedIn() {
                guard let episodes = ApiServerHandler.shared.retrieveEpisodeTaskSynchronouusly(podcastUuid: podcast.uuid) else { return }

                DataManager.shared.saveBulkEpisodeSyncInfo(episodes: DataConverter.convert(syncInfoEpisodes: episodes))
                podcast.forceRefreshEpisodeFrom = nil
            }
        }
    }

    public func refresh(podcast: Podcast, from episodeUuid: String) async {
        podcast.forceRefreshEpisodeFrom = episodeUuid
        markRefreshStarted()
        await withCheckedContinuation { continuation in
            refresh(podcasts: [podcast]) { _ in
                if SyncManager.isUserLoggedIn() {
                    guard let episodes = ApiServerHandler.shared.retrieveEpisodeTaskSynchronouusly(podcastUuid: podcast.uuid) else { return }

                    DataManager.shared.saveBulkEpisodeSyncInfo(episodes: DataConverter.convert(syncInfoEpisodes: episodes))
                    podcast.forceRefreshEpisodeFrom = nil
                }
                continuation.resume()
            }
        }
    }

    public func refreshPodcasts(forceEvenIfRefreshedRecently: Bool = false) {
        if !forceEvenIfRefreshedRecently {
            if let lastRefreshStartTime = ServerSettings.lastRefreshStartTime(), fabs(lastRefreshStartTime.timeIntervalSinceNow) < RefreshManager.minTimeBetweenRefreshes {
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

        markRefreshStarted()
        libraryRefresh.refresh(completion: nil)
    }

    private func markRefreshStarted() {
        UserDefaults.standard.set(Date(), forKey: ServerConstants.UserDefaults.lastRefreshStartTime)
    }

    #if !os(watchOS)
    private func refresh(podcasts: [Podcast], completion: @escaping (RefreshFetchResult) -> Void) {
        DispatchQueue.global().async { [weak self] in
            MainServerHandler.shared.refresh(podcasts: podcasts) { [weak self] refreshResponse in
                guard let self else { return }

                self.processPodcastRefreshResponse(refreshResponse, completion: completion)
            }
        }
    }
    #endif

    #if os(watchOS)
    // Watch OS 10 has a very very very weird issue that happened after using Xcode 16:
    // if the refresh call uses a [weak self] the system kills the app.
    // I'm not entirely sure why that happens but removing the weak part fixes the issue.
    // We can safely remove this method once we remove support to watchOS 10.
    private func refresh(podcasts: [Podcast], completion: @escaping (RefreshFetchResult) -> Void) {
        DispatchQueue.global().async { [self] in
            let watchOsMajorVersion = WKInterfaceDevice.current().systemVersion.split(separator: ".")[safe: 0]

            if watchOsMajorVersion == "10" {
                // Let's not use [weak self] so the app is not killed
                MainServerHandler.shared.refresh(podcasts: podcasts) { refreshResponse in
                    self.processPodcastRefreshResponse(refreshResponse, completion: completion)
                }

                return
            }

            MainServerHandler.shared.refresh(podcasts: podcasts) { [weak self] refreshResponse in
                guard let self else { return }

                self.processPodcastRefreshResponse(refreshResponse, completion: completion)
            }
        }
    }
    #endif

    public func refreshPodcasts(completion: @escaping (RefreshFetchResult) -> Void) {
        libraryRefresh.refresh(completion: completion)
    }

    /// Refreshes the library for a push, unless the refresh isn't worth its cost. The completion
    /// handler is called either way.
    public func refreshPodcasts(forPushOfEpisode episodeUuid: String?, completion: @escaping (RefreshFetchResult) -> Void) {
        libraryRefresh.refresh(onlyIf: { PushRefreshPolicy().isRefreshNeeded(forEpisode: episodeUuid) }, completion: completion)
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

        guard let result = response.result else {
            completion?(.failed)
            return
        }

        refreshQueue.addOperation(RefreshOperation(result: result, completionHandler: completion))
    }
}
