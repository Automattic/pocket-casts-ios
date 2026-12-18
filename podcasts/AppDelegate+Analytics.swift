import PocketCastsServer
import PocketCastsUtils
import PocketCastsDataModel
import UIKit

extension AppDelegate {
    private var shouldRegisterAdapters: Bool {
        UIApplication.shared.isProtectedDataAvailable && !Analytics.shared.adaptersRegistered
    }

    func setupAnalytics() {
        guard shouldRegisterAdapters else {
            return
        }

        var adapters: [AnalyticsAdapter] = []

        // Only setup if protected data is available, the user hasn't opted out, and we aren't already registered
        if !Settings.analyticsOptOut() {
            adapters = [
                AnalyticsLoggingAdapter(),
                TracksAdapter(userDefaults: SharedConstants.GroupUserDefaults.defaults),
                CrashLoggingAdapter()
            ]
#if DEBUG
            adapters.append(AnalyticsOSLogAdapter())
#endif
        }

        // LiveAnalyticsStreamer buffers events for all builds, sends when server enables liveAnalyticsUrl
        adapters.append(LiveAnalyticsStreamer())

        adapters.append(NotificationsCoordinator.shared)

        if FeatureFlag.userSatisfactionSurvey.enabled {
            adapters.append(UserSatisfactionSurveyManager.shared)
        }

        Analytics.register(adapters: adapters)
        Analytics.add(analyticsAppThemeProvider: AnalyticsAppThemeProvider())
    }

    func logActiveDownloadTasks() {
        Task {
            let tasks = await DownloadManager.shared.allTasks()

            let properties: [String: Any?] =  ["tasks_count": tasks.count]

            Analytics.track(.episodeDownloadTasks, properties: properties.compactMapValues({ $0 }))
        }
    }

    func logStaleDownloads() {
        let failedDownloadCount = DataManager.shared.failedDownloadedEpisodesCount()

        guard failedDownloadCount > 0 else {
            return
        }

        let oldestFailedDownload = DataManager.shared.oldestFailedEpisodeDownload()
        let newestFailedDownload = DataManager.shared.newestFailedEpisodeDownload()

        let properties: [String: Any?] =  ["failed_download_count": failedDownloadCount,
                                           "oldest_failed_download": oldestFailedDownload?.formatted(.iso8601),
                                           "newest_failed_download": newestFailedDownload?.formatted(.iso8601)]

        Analytics.track(.episodeDownloadsStale, properties: properties.compactMapValues({ $0 }))
    }

    func logDuplicateEpisodesCleanup() {
        let dataManager = DataManager.shared
        if let cleanup = dataManager.duplicateEpisodesCleanup {
            Analytics.track(.episodeDuplicatesCleanupFinished, properties: [
                "episodes": cleanup.episodes,
                "duplicated_episodes": cleanup.duplicatedEpisodes,
                "removed_rows": cleanup.removedRows,
                "orphaned_rows": cleanup.orphanedRows,
                "placeholder_rows": cleanup.placeholderRows,
                "duration_ms": Int(cleanup.duration * 1000)
            ])
        } else if let migrationError = dataManager.migrationError, migrationError.step == 80 {
            Analytics.track(.episodeDuplicatesCleanupFailed, properties: [
                "code": migrationError.code,
                "message": migrationError.message
            ])
        }
    }

    func addAnalyticsObservers() {
        // Signed out events
        NotificationCenter.default.addObserver(forName: .serverUserWillBeSignedOut, object: nil, queue: .main) { notification in
            guard let userInfo = notification.userInfo, let userIniated = userInfo["user_initiated"] as? Bool else {
                return
            }

            Analytics.track(.userSignedOut, properties: ["user_initiated": userIniated])
        }

        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { [weak self] _ in
            self?.setupAnalytics()
        }

        NotificationCenter.default.addObserver(forName: .duplicateEpisodeSavesPrevented, object: nil, queue: .main) { notification in
            guard let saves = notification.object as? DuplicateEpisodeSaves else {
                return
            }

            Analytics.track(.episodeDuplicateSavesPrevented, properties: [
                "episodes": saves.episodes,
                "placeholders": saves.placeholders,
                "repaired": saves.repaired
            ])
        }
    }

    /// Checks if we're missing the userId saved in the defaults, and retrieves it from the server if needed
    /// This should only need to be ran once.
    func retrieveUserIdIfNeeded() {
        guard
            let username = ServerSettings.syncingEmail(),
            let password = ServerSettings.syncingPassword(),
            ServerSettings.userId == nil
        else {
            return
        }

        FileLog.shared.addMessage("Missing User ID - Retrieving from the server")

        // Refresh the login, but only retrieve the userId
        ApiServerHandler.shared.validateLogin(username: username, password: password) { success, userId, _ in
            guard success, let userId else {
                return
            }

            ServerSettings.userId = userId
            NotificationCenter.default.post(name: .userLoginDidChange, object: nil)
        }
    }
}
