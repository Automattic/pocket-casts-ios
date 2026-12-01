import Foundation

public enum ServerConstants {
    public enum Urls {
        public static func main() -> String {
            production() ? "https://refresh.pocketcasts.com/" : "https://refresh.pocketcasts.net/"
        }

        public static func api() -> String {
            production() ? "https://api.pocketcasts.com/" : "https://api.pocketcasts.net/"
        }

        public static func cache() -> String {
            production() ? "https://cache.pocketcasts.com/" : "https://podcast-api.pocketcasts.net/"
        }

        public static func sharing() -> String {
            production() ? "https://sharing.pocketcasts.com/" : "https://sharing.pocketcasts.net/"
        }

        public static func discover() -> String {
            production() ? "https://static.pocketcasts.com/discover/" : "https://static.pocketcasts.net/discover/"
        }

        public static func image() -> String {
            production() ? "https://static.pocketcasts.com/" : "https://static.pocketcasts.net/"
        }

        public static func files() -> String {
            production() ? "https://files.pocketcasts.com/files/" : "https://files.pocketcasts.com/files/"
        }

        public static func share() -> String {
            production() ? "https://pca.st/" : "https://pcast.pocketcasts.net/"
        }

        public static func lists() -> String {
            production() ? "https://lists.pocketcasts.com/" : "https://lists.pocketcasts.net/"
        }

        public static func whatsNew() -> String {
            production() ? "https://static.pocketcasts.com/whats-new/v1/ios/" : "https://static.pocketcasts.net/whats-new/v1/ios/"
        }

        public static var search: String {
            production() ? "https://search.pocketcasts.com/" : "https://search.pocketcasts.net/"
        }

        public static var generatedTranscripts: String {
            production() ? "https://shownotes.pocketcasts.com/generated_transcripts/" : "https://shownotes.pocketcasts.net/generated_transcripts/"
        }

        public static var tvPair: String {
            production() ? "https://pocketcasts.com/pair" : "https://pocketcasts.net/pair"
        }

        public static let support = "https://support.pocketcasts.com/ios/"
        public static let cancelSubscription = "https://support.pocketcasts.com/knowledge-base/how-to-cancel-a-subscription/"
        public static let termsOfUse = "https://support.pocketcasts.com/article/terms-of-use/"
        public static let privacyPolicy = "https://support.pocketcasts.com/article/privacy-policy/"
        public static let plusInfo = "https://pocketcasts.com/plus/"
        public static let pocketcastsDotCom = "https://pocketcasts.com/"
        public static let automatticDotCom = "https://automattic.com/"
        public static let automatticWorkWithUs = "https://automattic.com/work-with-us/"
        public static let appStore = "https://apps.apple.com/app/id414834813"
        public static let appStoreReview = "https://apps.apple.com/app/id414834813?action=write-review"
        public static let podrollLearnMore = "https://support.pocketcasts.com/knowledge-base/podroll/"
        public static let supportPlaybackDownloadErrors = "https://support.pocketcasts.com/knowledge-base/download-and-playback-errors/"
        public static let supportEpisodeAccessIssues = "https://support.pocketcasts.com/knowledge-base/episode-access-issues/"
        public static let supportEpisodeNotFound = "https://support.pocketcasts.com/knowledge-base/episode-not-found/"
        public static let supportEpisodeServerProblem = "https://support.pocketcasts.com/knowledge-base/episode-server-problem/"
    }

    private static func production() -> Bool {
        guard let delegate = ServerConfig.shared.syncDelegate else {
            return true
        }
        return delegate.production()
    }

    public enum HttpConstants {
        public static let ok = 200
        public static let notModified = 304
        public static let unauthorized = 401
        public static let forbidden = 403
        public static let notFound = 404
        public static let serverError = 500
        public static let badRequest = 400
        public static let conflict = 409
    }

    public enum HttpHeaders {
        public static let lastModified = "Last-Modified"
        public static let ifModifiedSince = "If-Modified-Since"
        public static let ifNoneMatch = "If-None-Match"
        public static let contentType = "Content-Type"
        public static let accept = "Accept"
        public static let userAgent = "User-Agent"
        public static let authorization = "Authorization"
        public static let expires = "Expires"
        public static let cacheControl = "Cache-Control"
        public static let date = "Date"
        public static let etag = "ETag"
        public static let userRegion = "X-User-Region"
        public static let appLanguage = "X-App-Language"
    }

    public enum Values {
        static var apiScope: String {
            #if os(tvOS)
            return "tv"
            #else
            return "mobile"
            #endif
        }
        static let deviceTypeiOS: Int32 = 1
        static let syncingEmailKey = "SJSyncingEmail"
        static let syncingPasswordKey = "SJSyncingPwd"
        static let syncingV2TokenKey = "SJSyncV2Token"
        static let refreshTokenKey = "SJRefreshToken"
        static let appleAuthUserIDKey = "SJAppleAuthUserID"
        /// The public User-Agent sent to podcast hosts when requesting episode files,
        /// for example `Pocket Casts/8.25 (iOS)`.
        /// The private Pocket Casts API uses `ServerSyncDelegate.privateUserAgent()` instead.
        public static let appUserAgent = publicUserAgent(
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            platform: platformName
        )

        public static var platformName: String {
            #if os(watchOS)
            return "watchOS"
            #elseif os(tvOS)
            return "tvOS"
            #else
            return "iOS"
            #endif
        }

        static func publicUserAgent(version: String?, platform: String) -> String {
            guard let version, !version.isEmpty else {
                return "Pocket Casts (\(platform))"
            }
            return "Pocket Casts/\(version) (\(platform))"
        }

        /// The private User-Agent sent to Pocket Casts servers,
        /// for example `Pocket Casts/iOS/8.25`, `Pocket Casts/watchOS/8.25` or `Pocket Casts/tvOS/8.25`.
        public static func privateUserAgent(version: String, platform: String = platformName) -> String {
            "Pocket Casts/\(platform)/\(version)"
        }

        static let customStorageUsed = "SJCustomStorageUsed"
        static let customStorageNumFiles = "SJCustomStorageNumFiles"
        static let customStorageUserLimit = "SJCustomStorageUserLimit"

        static let oldEpisodeCutoff = 2.weeks
    }

    public enum UserDefaults {
        static let lastModifiedServerDate = "PCLastModifiedServerDate"
        static let lastSyncStartDate = "PCLastSyncStartDate"
        static let lastRefreshStartTime = "LastRefreshStartTime"
        static let lastRefreshEndTime = "SJLastRefreshDate"
        static let lastSyncTime = "SJLastSyncDate"
        static let syncingEmailLegacy = "SJSyncingEmail"
        static let historyServerLastModified = "SJHistoryServerLastModified"
        static let upNextServerLastModified = "SJUpNextServerLastModified"
        static let lastClearHistoryDate = "SJLastClearHistoryDate"
        static let pushToken = "SJPushToken"
        static let subscriptionPaid = "SJSubscriptionPaid"
        static let subscriptionExpiryDate = "SJSubscriptionExpiryDate"
        static let subscriptionAutoRenewing = "SJSubscriptionAutorenewing"
        static let subscriptionPlatform = "SJSubscriptionPlatform"
        static let subscriptionGiftDays = "SJSubscriptionGiftDays"
        public static let subscriptionGiftAcknowledgement = "SJSubscriptionGiftAcknowledgement"
        public static let subscriptionFrequency = "SJSubscriptionFrequency"
        static let subscriptionPodcasts = "SJSubscriptionPodcasts"
        static let subscriptionType = "SJSubscriptionType"
        static let subscriptionTier = "SJSubscriptionTier"
        public static let marketingOptInKey = "SJMarketingOptIn"
        static let marketingOptInNeedsSyncKey = "SJMarketingOptInNeedsSync"
        public static let audioOnlyKey = "SJAudioOnly"
        static let audioOnlyNeedsSyncKey = "SJAudioOnlyNeedsSync"
        public static let disableAiChaptersKey = "SJDisableAiChapters"
        static let disableAiChaptersNeedsSyncKey = "SJDisableAiChaptersNeedsSync"
        static let showWhatsNewDotKey = "SJShowWhatsNewDot"
        static let showWhatsNewDotNeedsSyncKey = "SJShowWhatsNewDotNeedsSync"
        static let subscriptionGiftAcknowledgementNeedsSyncKey = "SJGiftAcknowledgementNeedsSync"
        static let filesLastModifiedKey = "UserFilesLastModified"
        static let statsStartDate = "StatsStartDate"
        static let statsSyncStatus = "StatsSyncStatus"
        static let statsDynamicSpeedSeconds = "StatsDynamicSpeed"
        static let statsVariableSpeed = "StatsVariableSpeed"
        static let statsListenedTo = "StatsListenedTo"
        static let statsSkipped = "StatsSkipped"
        static let statsAutoSkip = "StatsIntroSKip"
        static let statsDynamicSpeedSecondsServer = "StatsDynamicSpeedServer"
        static let statsVariableSpeedServer = "StatsVariableSpeedServer"
        static let statsListenedToServer = "StatsListenedToServer"
        static let statsSkippedServer = "StatsSkippedServer"
        static let statsAutoSkipServer = "StatsIntroSkipServer"
        static let statsStartedDateServer = "StatsStartedDateServer"
        static let userId = "UserId"
        static let removeBannerAds = "SJSubscriptionRemoveBannerAds"
        static let removeDiscoverAds = "SJSubscriptionRemoveDiscoverAds"
        static let subscriptionCreateDate = "SJSubscriptionCreateDate"
    }

    public enum Limits {
        static let maxHistoryItems = 100
#if watchOS
        static let maxEpisodesToSync = 200
#else
        static let maxEpisodesToSync = 2000
#endif
    }
}
