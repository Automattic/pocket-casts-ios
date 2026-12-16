import PocketCastsDataModel
import PocketCastsServer
import UIKit
import PocketCastsUtils

class NavigationManager {
    /// A destination in the app, carrying the data needed to open it.
    enum Place {
        case podcastPage(PodcastTarget, source: PodcastScreenSource = .unknown)
        case folderPage(Folder, popToRootViewController: Bool = true)
        case episodePage(uuid: String, podcastUuid: String? = nil, timestamp: TimeInterval? = nil)
        case podcastList
        /// Opens Discover, optionally at a category or a list. When both are set, the category wins.
        case discoverPage(category: String? = nil, listID: String? = nil)
        case discoverNetworksPage
        /// Opens the playlists, or the playlist with the given UUID when it exists.
        case filterPage(uuid: String? = nil)
        case filterAdd
        case uploadedPage(fileURL: URL)
        case filesPage
        case subscriptionCancelledAcknowledgePage
        case subscriptionRequiredPage(rootViewController: UIViewController, source: PlusUpgradeViewSource = .unknown, context: OnboardingFlow.Context? = nil, flow: OnboardingFlow.Flow = .plusUpsell)
        case showPlusMarketingPage
        case showPrivacyPolicyPage
        case showTermsOfUsePage
        case showWhatsNewPage(WhatsNewInfo)
        case settingsAppearance(showThemeSelection: Bool = false)
        /// Opens the Profile tab, optionally at a row. `source` is an analytics source, used by the Playback row.
        case settingsProfile(row: ProfileRow? = nil, source: String? = nil)
        case settingsHeadphone
        case settingsRedeemGuestPass(url: URL)
        case showPromotionPage(promoCode: String? = nil)
        case showPromotionFinishedPage
        case supporterSignIn(SupporterSignInTarget)
        case supporterBundlePage(bundleUuid: String? = nil)
        case openUrlInSafariVC(urlString: String)
        case endOfYearStories
        case onboardingFlow(flow: OnboardingFlow.Flow? = nil, source: PlusUpgradeViewSource? = nil)
        case settingsGeneral(row: GeneralSettingsViewController.TableRow? = nil)
        case upNextPage
        case signUpPage
        case settingsPage(row: SettingsViewController.TableRow? = nil)
        case featurePage(name: String)
        case manualPlaylistsChooser(episode: Episode, rootViewController: UIViewController? = nil, source: String = "swipe")
        case deviceApprovePage(code: String?)

        /// The different ways a podcast page can be identified.
        enum PodcastTarget {
            case podcast(Podcast)
            case uuid(String)
            case info(PodcastInfo)
            /// Legacy `PodcastHeader` support
            case header(PodcastHeader)
            case searchResult(PodcastFolderSearchResult)
        }

        enum SupporterSignInTarget {
            case podcastInfo(PodcastInfo)
            case bundleUuid(String)
        }

        /// A row of the Profile tab. The raw values are the names used by `pktc://profile/<row>` deep links.
        enum ProfileRow: String {
            case stats
            case downloads
            case files
            case starred
            case bookmarks
            case listeningHistory = "history"
            case help
            case endOfYear = "playback"
        }

        /// Creates a destination that needs no data from its name, as used by `in_app_link` items of the What's New JSON.
        /// Returns `nil` for unknown names and for destinations that need data.
        init?(name: String) {
            switch name {
            case "podcastList": self = .podcastList
            case "discoverPage": self = .discoverPage()
            case "discoverNetworksPage": self = .discoverNetworksPage
            case "filterPage": self = .filterPage()
            case "filterPageAdd": self = .filterAdd
            case "filesPage": self = .filesPage
            case "subscriptionCancelledAcknowledgePage": self = .subscriptionCancelledAcknowledgePage
            case "showPlusMarketingPage": self = .showPlusMarketingPage
            case "showPrivacyPage": self = .showPrivacyPolicyPage
            case "showTermsOfUsePage": self = .showTermsOfUsePage
            case "appearancePage": self = .settingsAppearance()
            case "profilePage": self = .settingsProfile()
            case "headphoneSettings": self = .settingsHeadphone
            case "showPromotionPage": self = .showPromotionPage()
            case "showPromotionFinishedPage": self = .showPromotionFinishedPage
            case "supporterBundlePage": self = .supporterBundlePage()
            case "endOfYearStories": self = .endOfYearStories
            case "onboardingFlow": self = .onboardingFlow()
            case "generalSettingsPage": self = .settingsGeneral()
            case "upNextPage": self = .upNextPage
            case "signUpPage": self = .signUpPage
            case "settingsPage": self = .settingsPage()
            default: return nil
            }
        }
    }

    static let shared = NavigationManager()

    private weak var mainController: NavigationProtocol?
    var miniPlayer: MiniPlayerViewController?

    // MARK: - Navigation

    func navigateTo(_ place: Place, animated: Bool = true) {
        performNavigation(place, animated: animated)
    }

    func mainViewControllerDidLoad(controller: NavigationProtocol) {
        mainController = controller
    }

    func dismissPresentedViewController(completion: (() -> Void)? = nil) {
        mainController?.dismissPresentedViewController(completion: completion)
    }

    private func performNavigation(_ place: Place, animated: Bool) {
        switch place {
        case let .podcastPage(target, source):
            navigateToPodcast(target, source: source)
        case let .folderPage(folder, popToRootViewController):
            mainController?.navigateToFolder(folder, popToRootViewController: popToRootViewController)
        case let .episodePage(uuid, podcastUuid, timestamp):
            mainController?.navigateToEpisode(uuid, podcastUuid: podcastUuid, timestamp: timestamp)
        case .podcastList:
            mainController?.navigateToPodcastList(animated)
        case let .discoverPage(category, listID):
            if let category {
                mainController?.navigateToDiscover(category: category, animated: animated)
            } else if let listID {
                mainController?.navigateToDiscover(listID: listID, animated: animated)
            } else {
                mainController?.navigateToDiscover(animated)
            }
        case .discoverNetworksPage:
            mainController?.navigateToDiscoverNetworks(animated)
        case let .filterPage(uuid):
            let filter = uuid.flatMap { DataManager.shared.findPlaylist(uuid: $0) }
            mainController?.navigateToFilter(filter, animated: animated)
        case .filterAdd:
            mainController?.navigateToAddFilter()
        case let .uploadedPage(fileURL):
            mainController?.navigateToAddCustom(fileURL)
        case .filesPage:
            mainController?.navigateToFiles()
        case .subscriptionCancelledAcknowledgePage:
            mainController?.showSubscriptionCancelledAcknowledge()
        case let .subscriptionRequiredPage(rootViewController, source, context, flow):
            mainController?.showSubscriptionRequired(rootViewController, source: source, context: context, flow: flow)
        case .showPlusMarketingPage:
            mainController?.showPlusMarketingPage()
        case .showPrivacyPolicyPage:
            mainController?.showPrivacyPolicy()
        case .showTermsOfUsePage:
            mainController?.showTermsOfUse()
        case let .showWhatsNewPage(whatsNewInfo):
            mainController?.showWhatsNew(whatsNewInfo: whatsNewInfo)
        case let .settingsAppearance(showThemeSelection):
            mainController?.showSettingsAppearance(showThemeSelection: showThemeSelection)
        case let .settingsProfile(row, source):
            navigateToProfile(row: row, source: source, animated: animated)
        case .settingsHeadphone:
            mainController?.showHeadphoneSettings()
        case let .settingsRedeemGuestPass(url):
            mainController?.showRedeemGuestPass(url: url)
        case let .showPromotionPage(promoCode):
            mainController?.showPromotionPage(promoCode: promoCode)
        case .showPromotionFinishedPage:
            mainController?.showPromotionFinishedAcknowledge()
        case let .supporterSignIn(target):
            switch target {
            case let .podcastInfo(podcastInfo):
                mainController?.showSupporterSignIn(podcastInfo: podcastInfo)
            case let .bundleUuid(bundleUuid):
                mainController?.showSupporterSignIn(bundleUuid: bundleUuid)
            }
        case let .supporterBundlePage(bundleUuid):
            mainController?.showSupporterBundleDetails(bundleUuid: bundleUuid)
        case let .openUrlInSafariVC(urlString):
            mainController?.showInSafariViewController(urlString: urlString)
        case .endOfYearStories:
            mainController?.showEndOfYearStories()
        case let .onboardingFlow(flow, source):
            mainController?.showOnboardingFlow(flow: flow, source: source)
        case let .settingsGeneral(row):
            mainController?.showGeneralSettings(row: row)
        case .upNextPage:
            mainController?.navigateToUpNext(true)
        case .signUpPage:
            mainController?.showSignUp()
        case let .settingsPage(row):
            mainController?.showSettings(row: row)
        case let .featurePage(name):
            navigateToFeature(name: name)
        case let .manualPlaylistsChooser(episode, rootViewController, source):
            mainController?.presentManualPlaylistsChooser(for: episode, rootViewController: rootViewController, source: source)
        case let .deviceApprovePage(code):
            mainController?.showApproveDevice(code: code)
        }
    }

    private func navigateToPodcast(_ target: Place.PodcastTarget, source: PodcastScreenSource) {
        switch target {
        case let .podcast(podcast):
            mainController?.navigateToPodcast(podcast, source: source)
        case let .uuid(podcastUuid):
            if let podcast = DataManager.shared.findPodcast(uuid: podcastUuid, includeUnsubscribed: true) {
                mainController?.navigateToPodcast(podcast, source: source)
            }
        case let .info(podcastInfo):
            mainController?.navigateToPodcastInfo(podcastInfo, source: source)
        case let .header(podcastHeader):
            var podcastInfo = PodcastInfo()
            podcastInfo.uuid = podcastHeader.uuid
            podcastInfo.title = podcastHeader.title
            podcastInfo.shortDescription = podcastHeader.headerDescription
            podcastInfo.author = podcastHeader.author
            podcastInfo.iTunesId = podcastHeader.itunesId?.intValue

            mainController?.navigateToPodcastInfo(podcastInfo, source: source)
        case let .searchResult(searchResult):
            mainController?.navigateTo(podcast: searchResult, source: source)
        }
    }

    private func navigateToFeature(name: String) {
        if name == "suggestedFolders" {
            mainController?.navigateToSuggestedFolders()
        }
    }

    private func navigateToProfile(row: Place.ProfileRow?, source: String?, animated: Bool) {
        switch row {
        case .stats:
            mainController?.navigateToProfile(row: .allStats, animated: animated)
        case .downloads:
            mainController?.navigateToProfile(row: .downloaded, animated: animated)
        case .files:
            mainController?.navigateToProfile(row: .uploadedFiles, animated: animated)
        case .starred:
            mainController?.navigateToProfile(row: .starred, animated: animated)
        case .bookmarks:
            mainController?.navigateToProfile(row: .bookmarks, animated: animated)
        case .listeningHistory:
            mainController?.navigateToProfile(row: .listeningHistory, animated: animated)
        case .help:
            mainController?.navigateToProfile(row: .help, animated: animated)
        case .endOfYear:
            // A deep link can arrive out of season, or for a user the Profile banner isn't shown to,
            // so check the same rule the banner uses before opening the stories.
            Task { @MainActor [weak self] in
                let canShowPlayback = await Playback2026.checkEligibility()
                if canShowPlayback {
                    self?.mainController?.navigateToProfile(row: .playback2026Banner, source: source, animated: animated)
                } else {
                    Toast.show(L10n.playbackNotAvailable)
                }
            }
        case nil:
            mainController?.navigateToProfile(row: nil, animated: animated)
        }
    }

    func showNotificationsPermissionsModal(isNewAccount: Bool) {
        mainController?.showNotificationsPermissions(isNewAccount: isNewAccount)
    }
}

// MARK: - Helpers

extension NavigationManager {
    func showUpsellView(from controller: UIViewController, source: PlusUpgradeViewSource, context: OnboardingFlow.Context? = nil, flow: OnboardingFlow.Flow = .plusUpsell) {
        navigateTo(.subscriptionRequiredPage(rootViewController: controller, source: source, context: context ?? [:], flow: flow))
    }
}
