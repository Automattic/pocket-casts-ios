import Foundation

public enum FeatureFlag: String, CaseIterable {

    /// Whether logging of Tracks events in console are enabled
    case tracksLogging

    /// Whether logging the theme properties in the Tracks events
    case appThemePropertiesLogging

    /// Whether logging of Firebase events in console are enabled
    case firebaseLogging

    /// Whether End Of Year feature is enabled
    case endOfYear

    /// Show the modal about the partnership with Slumber Studios
    case slumber

    /// Enable the AVExportSession parallel download of any playing episode
    case streamAndCachePlayingEpisode

    /// Enables the Kids banner
    case kidsProfile

    /// Run a vacuum process on the database in order to optimize data fetch
    case runVacuumOnVersionUpdate

    /// Enable the End of Year 2024 recap
    case endOfYear2024

    /// Push two auto downloads on subscribe of a podcast
    case autoDownloadOnSubscribe

    /// Enable the winback screen and flow
    case winback

    /// Enable/Disable the podcast feed reload feature
    case podcastFeedUpdate

    /// Enable Disable the use of suggested folders
    case suggestedFolders

    /// Enable the generated transcript
    case generatedTranscripts

    /// Enable synced transcripts with playback timing
    case syncedTranscripts

    /// Encourage Account Creation
    case encourageAccountCreation

    /// Enable Libro.fm icons in Paywall
    case libroFm

    /// Any time watch data is sent, we refresh the watch logs and save them to a file for sending to Zendesk or exporting
    case refreshAndSaveWatchLogsOnSend

    /// Avoid replace actions for Up Next episode queue when swapping the currently playing episode
    case avoidReplaceOnEpisodeSwap

    /// Recommendations including discover v3 support
    case recommendations

    /// Cancel Subscription Survey
    case cancelSubscriptionSurvey

    /// Ignore server IAP check
    case newOfferEligibilityCheck

    /// When replacing an episode list with a new one, use the provided episode instead of Up Next Queue
    case replaceSpecificEpisode

    /// Shows transcript excerpt in episode detail
    case episodeDetailTranscript

    /// Include banner ad atop the podcasts list. This is fetched from ths server so can be disabled from there as well.
    case bannerAdPodcasts

    /// Include the banner ad atop the player screen. This is fetched from ths server so can be disabled from there as well.
    case bannerAdPlayer

    /// Improves configuration for the streaming requet download session
    case streamingCustomSessionConfiguration

    /// Adds Discover category user recommendations
    case smartCategories

    /// Enabled the attributed text view in the Data Usage warning Sheet
    case useDescriptiveActionAttributedTextView

    /// Use the new upgrade screens with Variant B timeline before features
    case newOnboardingVariant

    /// Retry failed downloads and stream without the user agent
    case retryWithoutUserAgent

    /// Show a satisfaction survey before prompting to rate
    case userSatisfactionSurvey

    /// Limit playback position changes when switching episodes
    case limitPlaybackPositionChanges

    /// Adds a sharing button to the transcript view
    case shareTranscripts

    /// Skips switching player to downloaded file if already playing from the same cached streamed file
    case doNotSwitchToDownloadedFile

    /// Do not show the free trial timeline on the upgrade screens on all variants
    case newOnboardingUpgradeTrialTimeline

    /// Use the new predictive endpoint and show predictions
    case searchPredictive

    /// Enable reloading the subscription status in App Delegate
    case earlyReloadSubscriptionStatus

    /// Enable localization headers
    case enableLocalizationHeaders

    /// Enable the End of Year 2025 recap
    case endOfYear2025

    /// Enable the End of Year to use first story as loading screen
    case endOfYearLoadIsFirstStory

    /// Upgrades the Effects Player's AudioReadTask to a QOS level of "userInitiated" from "default"
    case effectsPlayerQOSUpgrade

    /// Uses the PlaylistMetadataLoader cache before running the query (the query will update when it's done)
    case playlistDataCacheBeforeQuery

    /// Use cellular-specific network APIs instead of expensive network APIs
    case useCellularNetworkApis

    /// Optimizes manual playlist queries with improved deduplication
    case optimizeManualPlaylistQueries

    /// Use a background queue for streaming callbacks
    case useBackgroundQueueForStreamingCallback

    /// Moves the shouldKeepPlaying after we check that the episode is over
    case checkFinishedTimeBeforeShouldKeepPlaying

    /// Activate audio session to enable multi-speaker selection in route picker
    case activateAudioSessionForRoutePicker

    /// Don't autoplay when route changes
    case dontAutoplayOnRouteChange

    /// Allow the release of the Media Exporter when is no longer being used by the player
    case releaseMediaExporterWhenNoLongerActive

    /// Fix Watch app overwriting phone's Up Next queue by adding debouncing and fixing timestamp comparison logic
    case watchUpNextSyncFix

    /// Enable VoiceBoostN with updated description copy (TestFlight only)
    case voiceBoostN

    /// Adds invalidation to the playlist cache on appearance when its been > 30 seconds
    case playlistCacheInvalidation

    /// Use WCSessionFileTransfer to send logs from watchOS to iPhone instead of sendMessage reply
    case watchLogFileTransfer

    /// Skip Up Next sync when protected data is unavailable to prevent sync with incorrect UserDefaults values
    case skipSyncWhenProtectedDataUnavailable

    /// Check if protected data is available before running migrations that touch keychain
    case checkProtectedDataBeforeMigration

    /// Use transferUserInfo API for watch-to-phone actions and sendMessage for phone-to-watch state updates
    case watchTransferUserInfoApi

    /// Remove the 50-episode limit when syncing Up Next to Apple Watch
    case unlimitedWatchUpNextSync

    /// On pause, sync the playback position directly between the watch and phone over
    /// WatchConnectivity (both directions) so progress appears on the other device without a manual refresh
    case watchPlaybackProgressLocalSync

    /// Ensure that tmp files are removed when no longer needed
    case cleanUpTmpFiles

    /// Display playback errors on player
    case displayErrorsOnPlayer

    /// Detect truncated background sync downloads by comparing received bytes to Content-Length
    case detectTruncatedBackgroundSyncDownloads

    /// Track network data usage per episode/connection type in the NetworkDataUsage table
    case trackNetworkDataUsage

    /// Show the listening activity heatmap on the Stats screen
    case statsHeatmap

    /// Show explicit content badges on podcasts
    case showExplicitBadges

    /// Enable the Share Profile feature
    case shareProfile

    /// Enable the Up Next sort button
    case upNextSort

    /// Enable Generated Chapters
    case generatedChapters

    /// Enable HLS streaming playback
    case hls

    /// A new "Troubleshooting" screen for detecting orphaned episodes and more.
    case troubleshooting

    /// Enable Smart Bookmarks
    case smartBookmarks

    /// Use best frame when capturing a thumbnail for video cells
    case captureBestFrame

    /// Introduce Smart Bookmarks with a tip in the player and a "New" badge on the Add Bookmark row.
    ///
    /// The promo runs for 8.19, 8.20 and 8.21 only. Remove this flag and `SmartBookmarksPromo` when 8.22 is cut.
    case smartBookmarksPromo

    /// Tell the server that no podcast wants new episode pushes while the "New Episodes"
    /// notification group is off, instead of relying on the named settings sync
    case newEpisodeNotificationsPushOptOut

    /// Enable the What's New feed
    case whatsNewFeed

    /// Show the What's New feed's research messages, which ask the user to answer a poll
    case whatsNewPolls

    /// Don't pause on a route change while a play request is activating the audio session
    case ignoreRouteChangeWhilePlayRequestPending

    /// Ignore non-200 responses (such as 304 Not Modified) to the background Up Next sync instead of treating them as an empty queue
    case ignoreUnsuccessfulBackgroundUpNextSync

    /// Show the full screen player and its tabs side by side on large screens (iOS 27.1+),
    /// over a blurred artwork background
    case largeScreenNowPlaying

    /// Show the synced transcript timing debug overlay at the bottom of the transcript (debug builds only)
    case transcriptDebugOverlay

    /// Enable Playback 2026 (the yearly listening recap). Also the remote kill switch: turning it off in
    /// Remote Config (`playback_2026`) hides every entry point and exits a running flow
    case playback2026

    /// Show the Played Podcasts option in the Podcasts tab, which hides podcasts with nothing left to listen to
    case hidePlayedPodcasts

    /// Give a new episode the ID after the largest one in the table instead of a random ID
    case sequentialEpisodeIds

    /// During the first full sync, request each podcast's episode state at the same time as the podcast, instead of
    /// after adding it on the queue that adds podcasts one at a time
    case fullSyncEpisodeStateInParallel

    /// In a full sync, save a playlist the server sent no episodes for (every smart playlist, and any empty manual one) without querying its local episodes
    case skipEmptyPlaylistQueriesInFullSync

    /// Use StoreKit 2 for in-app purchases instead of StoreKit 1. Also the remote kill switch:
    /// turning it off in Remote Config (`storekit2_purchases`) goes back to StoreKit 1 on the next launch
    case storeKit2Purchases

    /// Count smart playlists, list the episodes of those that match few episodes and pick their artwork without walking the episode table in index order, and load the Playlists tab's counts and artwork three queries at a time
    case efficientPlaylistQueries

    /// When a podcast is followed, send a HEAD request for its newest episode to update the episode's file type and size
    case newPodcastMetadataRequest

    /// Round the introductory offer discount percentage shown on the upgrade screens to the nearest multiple of 5%
    case roundDiscountPercent

    /// Round the introductory offer discount percentage between 40 and 60 percent to be 50
    case roundDiscountToFifty

    /// Update the app icon badge after a background refresh finishes, rather than before it starts,
    /// and wait for the badge write to land before signalling the background task as complete
    case updateBadgeAfterBackgroundRefresh

    /// Apply the Up Next queue from sync in bulk, and only write the rows whose position changed when saving the queue order
    case efficientUpNextSaves

    /// Offer the Paper theme: warm ink on paper, serif text and a light player
    case paperTheme

    /// Set the Classic theme in the Pocket Casts typeface
    case pocketCastsFont

    /// Show the Pocket Casts logo beside the Podcasts title in the Classic theme
    case classicLogo

    /// Let the user pick their own accent color on top of any theme
    case customAccentColor

    /// Let a Focus mode switch the theme
    case focusThemes

    public var enabled: Bool {
        if let overriddenValue = FeatureFlagOverrideStore().overriddenValue(for: self) {
            return overriddenValue
        }

        return `default`
    }

    public var `default`: Bool {
        switch self {
        case .tracksLogging:
            false
        case .appThemePropertiesLogging:
            if BuildEnvironment.current == .debug {
                false
            } else {
                true
            }
        case .firebaseLogging:
            false
        case .endOfYear:
            false
        case .slumber:
            false
        case .streamAndCachePlayingEpisode:
            true
        case .kidsProfile:
            false
        case .runVacuumOnVersionUpdate:
            false
        case .endOfYear2024:
            false
        case .autoDownloadOnSubscribe:
            true
        case .winback:
            true
        case .podcastFeedUpdate:
            true
        case .suggestedFolders:
            true
        case .generatedTranscripts:
            true
        case .syncedTranscripts:
            true
        case .libroFm:
            false
        case .encourageAccountCreation:
            true
        case .refreshAndSaveWatchLogsOnSend:
            true
        case .avoidReplaceOnEpisodeSwap:
            true
        case .recommendations:
            true
        case .cancelSubscriptionSurvey:
            true
        case .newOfferEligibilityCheck:
            true
        case .replaceSpecificEpisode:
            true
        case .episodeDetailTranscript:
            true
        case .bannerAdPodcasts:
            false
        case .bannerAdPlayer:
            false
        case .streamingCustomSessionConfiguration:
            true
        case .smartCategories:
            true
        case .useDescriptiveActionAttributedTextView:
            true
        case .newOnboardingVariant:
            true
        case .retryWithoutUserAgent:
            true
        case .userSatisfactionSurvey:
            true
        case .limitPlaybackPositionChanges:
            true
        case .shareTranscripts:
            true
        case .doNotSwitchToDownloadedFile:
            true
        case .newOnboardingUpgradeTrialTimeline:
            true
        case .searchPredictive:
            true
        case .earlyReloadSubscriptionStatus:
            true
        case .enableLocalizationHeaders:
            true
        case .endOfYear2025:
            false
        case .endOfYearLoadIsFirstStory:
			true
        case .effectsPlayerQOSUpgrade:
            true
        case .playlistDataCacheBeforeQuery:
            true
        case .useCellularNetworkApis:
            true
        case .optimizeManualPlaylistQueries:
            true
        case .useBackgroundQueueForStreamingCallback:
			true
        case .checkFinishedTimeBeforeShouldKeepPlaying:
            true
        case .activateAudioSessionForRoutePicker:
            true
        case .dontAutoplayOnRouteChange:
            true
        case .releaseMediaExporterWhenNoLongerActive:
            true
        case .watchUpNextSyncFix:
            true
        case .voiceBoostN:
            false
        case .playlistCacheInvalidation:
            true
        case .watchLogFileTransfer:
            true
        case .skipSyncWhenProtectedDataUnavailable:
            true
        case .checkProtectedDataBeforeMigration:
			      true
        case .watchTransferUserInfoApi:
            true
        case .unlimitedWatchUpNextSync:
            true
        case .watchPlaybackProgressLocalSync:
            true
        case .cleanUpTmpFiles:
            true
        case .displayErrorsOnPlayer:
            true
        case .detectTruncatedBackgroundSyncDownloads:
            true
        case .trackNetworkDataUsage:
            true
        case .statsHeatmap:
            true
        case .showExplicitBadges:
            true
        case .shareProfile:
            BuildEnvironment.current == .debug
        case .upNextSort:
            true
        case .generatedChapters:
            BuildEnvironment.current == .debug
        case .hls:
            true
        case .troubleshooting:
            true
        case .smartBookmarks:
            true
        case .captureBestFrame:
            true
        case .smartBookmarksPromo:
            true
        case .newEpisodeNotificationsPushOptOut:
            true
        case .whatsNewFeed:
            true
        case .whatsNewPolls:
            false
        case .ignoreRouteChangeWhilePlayRequestPending:
            true
        case .ignoreUnsuccessfulBackgroundUpNextSync:
            true
        case .largeScreenNowPlaying:
            true
        case .transcriptDebugOverlay:
            false
        case .playback2026:
            BuildEnvironment.current == .debug
        case .hidePlayedPodcasts:
            true
        case .sequentialEpisodeIds:
            true
        case .fullSyncEpisodeStateInParallel:
            true
        case .skipEmptyPlaylistQueriesInFullSync:
            true
        case .storeKit2Purchases:
            false
        case .efficientPlaylistQueries:
            true
        case .newPodcastMetadataRequest:
            false
        case .roundDiscountPercent:
            true
        case .roundDiscountToFifty:
            true
        case .updateBadgeAfterBackgroundRefresh:
            true
        case .paperTheme:
            BuildEnvironment.current == .debug
        case .pocketCastsFont:
            BuildEnvironment.current == .debug
        case .classicLogo:
            BuildEnvironment.current == .debug
        case .customAccentColor:
            BuildEnvironment.current == .debug
        case .focusThemes:
            BuildEnvironment.current == .debug
        case .efficientUpNextSaves:
            true
        }
    }

    /// Remote Feature Flag
    /// This should match a Firebase Remote Config Parameter name (key)
    public var remoteKey: String? {
        switch self {
        case .endOfYear2025:
            "end_of_year_2025"
        case .encourageAccountCreation:
            "encourage_account_creation_recurring"
        case .playback2026:
            "playback_2026"
        case .storeKit2Purchases:
            "storekit2_purchases"
        default:
            rawValue.lowerSnakeCased()
        }
    }
}

extension FeatureFlag: OverrideableFlag {
    public var description: String {
        rawValue
    }

    public var canOverride: Bool {
        true
    }
}
