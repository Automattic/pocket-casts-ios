import AppIntents
import AutomatticRemoteLogging
import BackgroundTasks
import Combine
import Firebase
import Foundation
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import Sentry

class AppDelegate: UIResponder, UIApplicationDelegate {
    private static let initialRefreshDelay = 1.second
    private static let minTimeBetweenRefreshes = 5.minutes

    private let shortcutManager = ShortcutManager()
    private let badgeHelper = BadgeHelper()

    @objc var backgroundSessionCompletionHandler: (() -> Void)?

    var window: UIWindow?
    var progressDialog: ShiftyLoadingAlert?
    var modalController: UINavigationController?

    lazy var appLifecycleAnalytics = AppLifecycleAnalytics()

    private var backgroundSignOutListener: BackgroundSignOutListener?
    private var isWaitingForStartupToBecomeActive = false
    private(set) var appInstallState: AppLifecycleAnalytics.AppInstallState?

    lazy var whatsNew = WhatsNew()

    // MARK: - App Lifecycle

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        ImageManager.readDisplayScale()
        ImageManager.setupManager()

        #if DEBUG
        QALaunchHooks.prepareForLaunch()
        #endif

        configureFirebase()

        setupSecrets()
        addAnalyticsObservers()
        setupAnalytics()

        DataManager.logger = SentryLogger()
        ServerConfig.shared.errorLogger = SentryLogger()

        // Nothing that uses the database starts until the startup sequence has opened it.
        AppStartup.shared.whenReady { [weak self] in
            self?.startServices()
        }
        AppStartup.shared.start()

        appInstallState = appLifecycleAnalytics.checkApplicationInstalledOrUpgraded()

        if let appInstallState {
            switch appInstallState {
            case .updated:
                Settings.shouldShowNewFilterTip = false
                Settings.shouldShowNewFilterTipInCreationView = false
            case .installed:
                //Never show the podcast feed reload tooltip for fresh install
                Settings.shouldShowPodcastFeeReloadTip = false
                Settings.shouldShowPodcastViewChangesTip = false
                Settings.shouldShowRecentlyPlayedSortingTip = false
                Settings.shouldShowUpNextSortDurationTip = false
                Settings.shouldShowPlaylistsOnboarding = false
                // Anchor the EAC cadence on fresh install so the modal waits a full interval before
                // its first show (existing users updating leave it nil and see it immediately).
                Settings.encourageAccountCreationReferenceDate = Date()
            case .sameVersion:
                break
            }
        }

        let defaults = UserDefaults.standard

        // check to see that this app has a unique ID, if not create one
        let uniqueId = defaults.string(forKey: Constants.UserDefaults.appId)
        if uniqueId?.count ?? 0 < 1 {
            let uuid = UUID().uuidString
            defaults.set(uuid, forKey: Constants.UserDefaults.appId)
        }

        setupRoutes()

        if Settings.shouldResultEndOfYearSyncStatus {
            Settings.setHasSyncedEpisodesForPlayback(false, year: 2025)
            Settings.setHasSyncedEpisodesForPlaybackAsPlusUser(false, year: 2025)
            Settings.shouldResultEndOfYearSyncStatus = false
        }

        // The notification delegate and the background task handler have to be set before launch
        // finishes. They wait for the startup sequence before they use the database.
        NotificationsHelper.shared.register(checkToken: false)
        setupBackgroundRefresh()

        return true
    }

    /// Starts everything that uses the database, once the startup sequence has opened it.
    private func startServices() {
        if appInstallState == .installed {
            WhatsNewManager.shared.startFeed()
        }

        GoogleCastManager.shared.setup()
        PocketCastsAppShortcutsProvider.updateAppShortcutParameters()

        DispatchQueue.global().async { [weak self] in
            guard let self else {
                return
            }

            ServerConfig.shared.syncDelegate = ServerSyncManager.shared
            ServerConfig.shared.playbackDelegate = PlaybackManager.shared
            checkDefaults()

            logActiveDownloadTasks()
            logStaleDownloads()
            postLaunchSetup()
            checkIfRestoreCleanupRequired()

            ImageManager.shared.removeUnrequestedPodcastImages()
            ImageManager.shared.updatePodcastImagesIfRequired()
            WidgetHelper.shared.cleanupAppGroupImages()
            FingerprintTimingManager.removeOrphanedFiles()
            SiriShortcutsManager.shared.setup()

            DownloadManager.shared.startAllQueued()

            if FeatureFlag.enableLocalizationHeaders.enabled {
                LocalizationHelper.provider = InternationalizationProvider(userRegion: Settings.userRegion())
            }

            #if DEBUG
            QALaunchHooks.runIfRequested()
            #endif
        }

        badgeHelper.setup()
        WatchManager.shared.setup()
        shortcutManager.listenForShortcutChanges()

        IAPHelper.shared.setup(hasSubscription: SubscriptionHelper.hasActiveSubscription())

        setupSignOutListener()

        BookmarkEnrichmentObserver.shared.start()

        if FeatureFlag.earlyReloadSubscriptionStatus.enabled,
           SyncManager.isUserLoggedIn(),
           appInstallState == .updated {
            ApiServerHandler.shared.retrieveSubscriptionStatus()
            FileLog.shared.addMessage("Reload subscription status early as the app updated")
        }
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        handleEnterBackground()
    }

    func handleEnterBackground() {
        scheduleNextBackgroundRefresh()
        FileLog.shared.forceFlush()

        UserDefaults.standard.set(Date(), forKey: Constants.UserDefaults.lastAppCloseDate)
        if AppStartup.shared.isReady {
            badgeHelper.updateBadge()
        }

        appLifecycleAnalytics.didEnterBackground()
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        handleBecomeActive()
    }

    func handleBecomeActive() {
        guard AppStartup.shared.isReady else {
            guard !isWaitingForStartupToBecomeActive else { return }
            isWaitingForStartupToBecomeActive = true
            AppStartup.shared.whenReady { [weak self] in
                self?.isWaitingForStartupToBecomeActive = false
                if UIApplication.shared.applicationState == .active {
                    self?.handleBecomeActive()
                }
            }
            return
        }

        setupSignOutListener()
        appLifecycleAnalytics.didBecomeActive()

        if FeatureFlag.whatsNewFeed.enabled {
            WhatsNewManager.shared.refreshIfNeeded()
        }

        // give the network a few seconds to come up before refreshing, also only refresh if the last refresh was more than 5 minutes ago
        let lastUpdateTime = ServerSettings.lastRefreshEndTime()
        if DateUtil.hasEnoughTimePassed(since: lastUpdateTime, time: AppDelegate.minTimeBetweenRefreshes) {
            Timer.scheduledTimer(withTimeInterval: AppDelegate.initialRefreshDelay, repeats: false, block: { _ in
                RefreshManager.shared.refreshPodcasts()
            })
        } else {
            DispatchQueue.global(qos: .userInitiated).async {
                PodcastManager.shared.checkForPendingAndAutoDownloads()
                UserEpisodeManager.checkForPendingUploads()
            }
        }
        PlaybackManager.shared.updateIdleTimer()
        PlaybackManager.shared.reconcileSleepTimerLiveActivity()
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        backgroundSessionCompletionHandler = completionHandler
    }

    // This method will be invoked even if the application was launched or resumed because of the remote notification. The respective delegate methods will be invoked first. Note that this behavior is in contrast to application:didReceiveRemoteNotification:, which is not called in those cases, and which will not be invoked if this method is implemented.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any], fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        AppStartup.shared.whenReady {
            RefreshManager.shared.refreshPodcasts(completion: { refreshFetchResult in
                self.updateBadgeAfterRefresh {
                    completionHandler(self.convertRefreshResult(result: refreshFetchResult))
                }
            })
            self.badgeHelper.updateBadge()
        }
    }

    private func updateBadgeAfterRefresh(then completion: @escaping () -> Void) {
        guard FeatureFlag.updateBadgeAfterBackgroundRefresh.enabled else {
            completion()
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            self.badgeHelper.updateBadge()
            completion()
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.reduce(into: "") { $0 += String(format: "%02X", $1) }

        AppStartup.shared.whenReady {
            PodcastManager.shared.didReceiveToken(token)
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        ServerSettings.removePushToken()
    }

    func application(_ application: UIApplication, didChangeStatusBarFrame oldStatusBarFrame: CGRect) {
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.statusBarHeightChanged)
    }

    func applicationWillTerminate(_ application: UIApplication) {
        guard AppStartup.shared.isReady else { return }

        GoogleCastManager.shared.teardown()
        RefreshManager.shared.cancelAllRefreshes()

        badgeHelper.teardown()
        shortcutManager.stopListeningForShortcutChanges()

        IAPHelper.shared.tearDown()
        UIApplication.shared.endReceivingRemoteControlEvents()
    }

    @objc func miniPlayer() -> MiniPlayerViewController? {
        NavigationManager.shared.miniPlayer
    }

    func openEpisode(_ episodeUuid: String, from podcast: Podcast, timestamp: TimeInterval? = nil) {
        DispatchQueue.main.async {
            self.hideProgressDialog()

            guard let episode = DataManager.shared.findEpisode(uuid: episodeUuid) else {
                // for some reason we can't find this episode, so open the podcast instead
                FileLog.shared.addMessage("Unable to find episode with uuid \(episodeUuid), opening podcast `\(podcast.title ?? "")` instead")
                NavigationManager.shared.navigateTo(.podcastPage(.podcast(podcast)))

                return
            }
            NavigationManager.shared.navigateTo(.episodePage(uuid: episode.uuid, timestamp: timestamp))
        }
    }

    func hideProgressDialog() {
        if Thread.current.isMainThread {
            progressDialog?.hideAlert(false)
            progressDialog = nil
        } else {
            DispatchQueue.main.async {
                self.progressDialog?.hideAlert(false)
                self.progressDialog = nil
            }
        }
    }

    func openPlayerWhenReadyFromExternalEvent() {
        guard miniPlayer()?.playerOpenState != .open, miniPlayer()?.playerOpenState != .animating else { return }

        // when opening from an external event, we need to give the app time to set itself up and launch. As dodgy as this is, it means waiting a bit before launching the player
        SwiftUtils.performAfterDelayOnMainThread(1.0, closure: {
            guard let miniPlayer = self.miniPlayer(), miniPlayer.playerOpenState != .animating, miniPlayer.playerOpenState != .open else { return }

            miniPlayer.openFullScreenPlayer()
        })
    }


    private func setupBackgroundRefresh() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Constants.Values.refreshTaskId, using: .main) { task in
            FileLog.shared.addMessage("Background refresh called")
            MainActor.assumeIsolated {
                self.handleAppRefresh(task: task)
            }
        }
    }

    private func scheduleNextBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Constants.Values.refreshTaskId)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 30.minutes)

        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            FileLog.shared.addMessage("Could not schedule app refresh: \(error.localizedDescription)")
        }
    }

    private func handleAppRefresh(task: BGTask) {
        scheduleNextBackgroundRefresh()

        let startDate = Date()
        task.expirationHandler = {
            FileLog.shared.addMessage("Background refresh timed out after \(startDate.elapsedTimeDescription)")
        }

        AppStartup.shared.whenReady {
            RefreshManager.shared.refreshPodcasts(completion: { refreshFetchResult in
                FileLog.shared.addMessage("Background refresh finished in \(startDate.elapsedTimeDescription) with result \(refreshFetchResult)")
                self.updateBadgeAfterRefresh {
                    task.setTaskCompleted(success: refreshFetchResult != .failed)
                }
            })
            self.badgeHelper.updateBadge()
        }
    }

    private func configureFirebase() {
        FirebaseApp.configure()

        FirebaseManager.refreshRemoteConfig() { [weak self] _ in
            self?.updateEndOfYearRemoteValue()
            self?.updateRemoteFeatureFlags()
        }
    }

    func updateRemoteFeatureFlags(forceReload: Bool = false) {
        guard BuildEnvironment.current != .debug || forceReload else { return }

        try? FeatureFlagOverrideStore().override(FeatureFlag.slumber, withValue: Settings.slumberPromoCode?.isEmpty == false)

        FeatureFlag.allCases.forEach { flag in
            if let remoteKey = flag.remoteKey {
                let remoteValue = RemoteConfig.remoteConfig().configValue(forKey: remoteKey)
                if remoteValue.source == .remote {
                    do {
                        FileLog.shared.console("Override \(flag): \(remoteValue.boolValue)")
                        try FeatureFlagOverrideStore().override(flag, withValue: remoteValue.boolValue)
                    } catch {
                        FileLog.shared.addMessage("Failed to set remote feature flag \(flag): \(error)")
                    }
                }
            }
        }
    }

    private func updateEndOfYearRemoteValue() {
        // Update if EOY requires an account to be seen
        EndOfYear.requireAccount = Settings.endOfYearRequireAccount
    }

    private func postLaunchSetup() {
        if !UserDefaults.standard.bool(forKey: "CreatedDefPlaylistsV2") {
            PlaylistManager.createDefaultPlaylists()
            UserDefaults.standard.set(true, forKey: "CreatedDefPlaylistsV2")
        }
        Task {
            await DownloadManager.shared.clearStuckDownloads()
        }
    }

    private func checkIfRestoreCleanupRequired() {
        let dataManager = DataManager.shared

        // find the oldest episode in our database listed as being downloaded
        let query = "episodeStatus = \(DownloadStatus.downloaded.rawValue) ORDER BY publishedDate ASC, addedDate ASC LIMIT 1"
        guard let oldestEpisode = dataManager.findEpisodeWhere(customWhere: query, arguments: nil), !oldestEpisode.downloaded(pathFinder: DownloadManager.shared) else { return }

        // if we get here then we have at least one episode that is listed as downloaded that's actually not, so we need to go through and check them all
        FileLog.shared.addMessage("Detected restore cleanup required")
        let allQuery = "episodeStatus = \(DownloadStatus.downloaded.rawValue)"
        let downloadedEpisodes = dataManager.findEpisodesWhere(customWhere: allQuery, arguments: nil)
        for episode in downloadedEpisodes {
            if !episode.downloaded(pathFinder: DownloadManager.shared) {
                // episode is listed as downloaded, but the file isn't there, fix this
                dataManager.saveEpisode(downloadStatus: .notDownloaded, episode: episode)
                dataManager.saveFrameCount(episode: episode, frameCount: 0)
            }
        }

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.manyEpisodesChanged)
    }

    private func convertRefreshResult(result: RefreshFetchResult) -> UIBackgroundFetchResult {
        switch result {
        case .failed:
            return UIBackgroundFetchResult.failed
        case .newData:
            return UIBackgroundFetchResult.newData
        case .noData:
            return UIBackgroundFetchResult.noData
        }
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let role = connectingSceneSession.role

        if role == .carTemplateApplication {
            FileLog.shared.addMessage("AppDelegate: CarPlay isConnected")
            return UISceneConfiguration(name: "Pocket Casts Car", sessionRole: UISceneSession.Role.carTemplateApplication)
        }

        return UISceneConfiguration(name: "Default Configuration", sessionRole: role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
        let includesCarPlay = sceneSessions.contains(where: { $0.role == .carTemplateApplication })

        if includesCarPlay {
            FileLog.shared.addMessage("AppDelegate: CarPlay didDiscard")
        }
    }

    // MARK: Secrets

    private func setupSecrets() {
        ServerCredentials.sharing = ApiCredentials.sharingServerSecret
    }

    private func setupSignOutListener() {
        guard backgroundSignOutListener == nil else {
            return
        }

        backgroundSignOutListener = BackgroundSignOutListener(presentingViewController: SceneHelper.rootViewController())
    }
}

struct SentryLogger: ErrorLogger {
    func log(error: Error, context: [String: String]?) {
        if BuildEnvironment.current == .appStore {
            let crumb = Breadcrumb()
            crumb.level = SentryLevel.info
            crumb.category = "grdb"
            crumb.message = error.localizedDescription
            SentrySDK.addBreadcrumb(crumb)
            return
        }

    #if os(iOS)
    CrashLoggingAdapter.shared?.crashLogging?.logError(error, tags: context ?? [:], level: .warning)
    #endif
    }
}
