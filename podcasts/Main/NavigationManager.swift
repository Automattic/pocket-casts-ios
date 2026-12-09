import PocketCastsDataModel
import PocketCastsServer
import UIKit
import PocketCastsUtils

class NavigationManager {
    enum Place: String {
        case podcastPage = "podcastPage"
        case folderPage = "folderPage"
        case episodePage = "episodePage"
        case podcastList = "podcastList"
        case discoverPage = "discoverPage"
        case discoverNetworksPage = "discoverNetworksPage"
        case filterPage = "filterPage"
        case filterAdd = "filterPageAdd"
        case uploadedPage = "uploadedPage"
        case filesPage = "filesPage"
        case subscriptionCancelledAcknowledgePage = "subscriptionCancelledAcknowledgePage"
        case subscriptionRequiredPage = "subscriptionRequiredPage"
        case showPlusMarketingPage = "showPlusMarketingPage"
        case showPrivacyPolicyPage = "showPrivacyPage"
        case showTermsOfUsePage = "showTermsOfUsePage"
        case showWhatsNewPage = "showWhatsNewPage"
        case settingsAppearance = "appearancePage"
        case settingsProfile = "profilePage"
        case settingsHeadphone = "headphoneSettings"
        case settingsRedeemGuestPass = "redeemGuestPassPage"
        case showPromotionPage = "showPromotionPage"
        case showPromotionFinishedPage = "showPromotionFinishedPage"
        case supporterSignIn = "supporterSignIn"
        case supporterBundlePage = "supporterBundlePage"
        case openUrlInSafariVC = "openSafariVCUrlPage"
        case endOfYearStories = "endOfYearStories"
        case onboardingFlow = "onboardingFlow"
        case settingsGeneral = "generalSettingsPage"
        case upNextPage = "upNextPage"
        case signUpPage = "signUpPage"
        case settingsPage = "settingsPage"
        case featurePage = "featurePage"
        case manualPlaylistsChooser = "manualPlaylistsChooser"
        case deviceApprovePage = "deviceApprovePage"
    }

    static let podcastKey = "podcast"
    /// Optional `PodcastScreenSource` saying where the podcast page is being opened from
    static let podcastSourceKey = "podcastSource"

    static let folderKey = "folder"
    static let popToRootViewController = "popToRootViewController"

    static let episodeUuidKey = "episode"
    static let episodeTimestamp = "episodeTimestamp"

    static let discoverCategoryKey = "discoverCategory"
    static let discoverListKey = "discoverList"

    static let filterUuidKey = "filterUuid"

    static let uploadFileKey = "uploadFile"

    static let subscriptionUpgradeVCKey = "subscriptionUpgradeVC"

    static let promotionInfoKey = "promotionInfoKey"

    static let supporterPodcastInfo = "supporterPodcastInfo"
    static let supporterBundleUuid = "supporterBundleUuid"

    static let whatsNewInfoKey = "WhatsNewInfo"

    static let safariVCUrlKey = "safariVCUrlKey"

    static let settingsRowKey = "settingsRow"
    static let settingsAppearanceShowThemeKey = "appearanceShowThemeKey"
    static let profileRowKey = "profileRow"
    static let profileRowStatsKey = "stats"
    static let profileRowDownloadsKey = "downloads"
    static let profileRowFilesKey = "files"
    static let profileRowStarredKey = "starred"
    static let profileRowBookmarksKey = "bookmarks"
    static let profileRowListeningHistoryKey = "history"
    static let profileRowHelpKey = "help"
    static let profileRowEndOfYearKey = "playback"
    static let redeemGuestPassURLKey = "redeemGuestPassURLKey"

    static let analyticsSourceKey = "analyticsSourceKey"

    static let deviceApproveCodeKey = "deviceApproveCodeKey"

    static let settingsGeneralRowKey = "generalSettingsRow"

    static let featureKey = "featureKey"

    static let manualPlaylistsChooserEpisodeKey = "manualPlaylistsChooserEpisodeKey"
    static let manualPlaylistsChooserRootKey = "manualPlaylistsChooserRootKey"
    static let manualPlaylistsChooserSourceKey = "manualPlaylistsChooserSourceKey"

    static let shared = NavigationManager()

    private weak var mainController: NavigationProtocol?
    var miniPlayer: MiniPlayerViewController?

    private var lastNavPlace: Place?
    private var lastNavData: NSDictionary?

    // MARK: - Navigation

    func navigateTo(_ place: Place, data: NSDictionary? = nil, animated: Bool = true) {
        performNavigation(place, data: data, animated: animated)
    }

    func mainViewControllerDidLoad(controller: NavigationProtocol) {
        mainController = controller
    }

    func dismissPresentedViewController(completion: (() -> Void)? = nil) {
        mainController?.dismissPresentedViewController(completion: completion)
    }

    private func performNavigation(_ place: Place, data: NSDictionary?, animated: Bool) {
        lastNavPlace = place
        lastNavData = data

        switch place {
        case .podcastPage:
            guard let data else { return }

            let source = data[NavigationManager.podcastSourceKey] as? PodcastScreenSource ?? .unknown

            if let podcast = data[NavigationManager.podcastKey] as? Podcast {
                mainController?.navigateToPodcast(podcast, source: source)
            }
            if let podcastUuid = data[NavigationManager.podcastKey] as? String {
                if let podcast = DataManager.shared.findPodcast(uuid: podcastUuid, includeUnsubscribed: true) {
                    mainController?.navigateToPodcast(podcast, source: source)
                }
            } else if let podcastInfo = data[NavigationManager.podcastKey] as? PodcastInfo {
                mainController?.navigateToPodcastInfo(podcastInfo, source: source)
            } else if let podcastHeader = data[NavigationManager.podcastKey] as? PodcastHeader {
                // legacy PodcastHeader support
                var podcastInfo = PodcastInfo()
                podcastInfo.uuid = podcastHeader.uuid
                podcastInfo.title = podcastHeader.title
                podcastInfo.shortDescription = podcastHeader.headerDescription
                podcastInfo.author = podcastHeader.author
                podcastInfo.iTunesId = podcastHeader.itunesId?.intValue

                mainController?.navigateToPodcastInfo(podcastInfo, source: source)
            } else if let searchResult = data[NavigationManager.podcastKey] as? PodcastFolderSearchResult {
                mainController?.navigateTo(podcast: searchResult, source: source)
            }
        case .folderPage:
            guard let data else { return }

            if let folder = data[NavigationManager.folderKey] as? Folder {
                mainController?.navigateToFolder(folder, popToRootViewController: (data[NavigationManager.popToRootViewController] as? Bool) ?? true)
            }
        case .episodePage:
            guard let data, let uuid = data[NavigationManager.episodeUuidKey] as? String else { return }

            mainController?.navigateToEpisode(uuid, podcastUuid: data[NavigationManager.podcastKey] as? String, timestamp: data[NavigationManager.episodeTimestamp] as? TimeInterval)
        case .podcastList:
            mainController?.navigateToPodcastList(animated)
        case .discoverPage:
            navigateToDiscover(data: data, animated: animated)
        case .discoverNetworksPage:
            mainController?.navigateToDiscoverNetworks(animated)
        case .filterPage:
            if let data, let filterUuid = data[NavigationManager.filterUuidKey] as? String, let filter = DataManager.shared.findPlaylist(uuid: filterUuid) {
                mainController?.navigateToFilter(filter, animated: animated)
            } else {
                mainController?.navigateToFilter(nil, animated: animated)
            }
        case .filterAdd:
            mainController?.navigateToAddFilter()
        case .uploadedPage:
            if let data, let fileURL = data[NavigationManager.uploadFileKey] as? URL {
                mainController?.navigateToAddCustom(fileURL)
            }
        case .filesPage:
            mainController?.navigateToFiles()
        case .subscriptionCancelledAcknowledgePage:
            mainController?.showSubscriptionCancelledAcknowledge()
        case .subscriptionRequiredPage:
            if let data, let rootVC = data[NavigationManager.subscriptionUpgradeVCKey] as? UIViewController {
                let source = (data["source"] as? PlusUpgradeViewSource) ?? .unknown
                let context = data["context"] as? OnboardingFlow.Context
                let flow = data["flow"] as? OnboardingFlow.Flow
                mainController?.showSubscriptionRequired(rootVC, source: source, context: context, flow: flow ?? .plusUpsell)
            }
        case .showPlusMarketingPage:
            mainController?.showPlusMarketingPage()
        case .showPrivacyPolicyPage:
            mainController?.showPrivacyPolicy()
        case .showTermsOfUsePage:
            mainController?.showTermsOfUse()
        case .showWhatsNewPage:
            if let data, let whatsNewInfo = data[NavigationManager.whatsNewInfoKey] as? WhatsNewInfo {
                mainController?.showWhatsNew(whatsNewInfo: whatsNewInfo)
            }
        case .settingsAppearance:
            var showThemeSelection = false
            if let data, let showThemeSelectionValue = data[NavigationManager.settingsAppearanceShowThemeKey] as? Bool {
                showThemeSelection = showThemeSelectionValue
            }
            mainController?.showSettingsAppearance(showThemeSelection: showThemeSelection)
        case .settingsProfile:
            navigateToProfile(data: data, animated: animated)
        case .settingsHeadphone:
            mainController?.showHeadphoneSettings()
        case .settingsRedeemGuestPass:
            guard let data, let url = data[NavigationManager.redeemGuestPassURLKey] as? URL else {
                return
            }
            mainController?.showRedeemGuestPass(url: url)
        case .showPromotionPage:
            var promoCode: String?
            if let data, let promoString = data[NavigationManager.promotionInfoKey] as? String {
                promoCode = promoString
            }
            mainController?.showPromotionPage(promoCode: promoCode)
        case .showPromotionFinishedPage:
            mainController?.showPromotionFinishedAcknowledge()
        case .supporterSignIn:
            if let data {
                if let podcastInfo = data[NavigationManager.supporterPodcastInfo] as? PodcastInfo {
                    mainController?.showSupporterSignIn(podcastInfo: podcastInfo)
                } else if let bundleUuid = data[NavigationManager.supporterBundleUuid] as? String {
                    mainController?.showSupporterSignIn(bundleUuid: bundleUuid)
                }
            }
        case .supporterBundlePage:
            var bundleUuid: String?
            if let data, let uuid = data[NavigationManager.supporterBundleUuid] as? String {
                bundleUuid = uuid
            }
            mainController?.showSupporterBundleDetails(bundleUuid: bundleUuid)
        case .openUrlInSafariVC:
            if let data, let urlString = data[NavigationManager.safariVCUrlKey] as? String {
                mainController?.showInSafariViewController(urlString: urlString)
            }
        case .endOfYearStories:
            mainController?.showEndOfYearStories()
        case .onboardingFlow:
            let flow: OnboardingFlow.Flow? = data?["flow"] as? OnboardingFlow.Flow
            let source = data?["source"] as? PlusUpgradeViewSource
            mainController?.showOnboardingFlow(flow: flow, source: source)
        case .settingsGeneral:
            mainController?.showGeneralSettings(row: data?[NavigationManager.settingsGeneralRowKey] as? GeneralSettingsViewController.TableRow)
        case .upNextPage:
            mainController?.navigateToUpNext(true)
        case .signUpPage:
            mainController?.showSignUp()
        case .settingsPage:
            let row = data?[NavigationManager.settingsRowKey] as? SettingsViewController.TableRow
            mainController?.showSettings(row: row)
        case .featurePage:
            navigateToFeature(data: data, animated: animated)
        case .manualPlaylistsChooser:
            if let episode = data?[NavigationManager.manualPlaylistsChooserEpisodeKey] as? Episode {
                let root = data?[NavigationManager.manualPlaylistsChooserRootKey] as? UIViewController
                let source = data?[NavigationManager.manualPlaylistsChooserSourceKey] as? String ?? "swipe"
                mainController?.presentManualPlaylistsChooser(for: episode, rootViewController: root, source: source)
            }
        case .deviceApprovePage:
            guard let data else { return }
            let code = data[NavigationManager.deviceApproveCodeKey] as? String

            mainController?.showApproveDevice(code: code)
        }
    }

    func navigateToDiscover(data: NSDictionary?, animated: Bool) {
        guard let data else {
            mainController?.navigateToDiscover(animated)
            return
        }

        if let category = data[NavigationManager.discoverCategoryKey] as? String {
            mainController?.navigateToDiscover(category: category, animated: animated)
            return
        }

        if let listId = data[NavigationManager.discoverListKey] as? String {
            mainController?.navigateToDiscover(listID: listId, animated: animated)
            return
        }
    }

    func navigateToFeature(data: NSDictionary?, animated: Bool) {
        guard let feature = data?[NavigationManager.featureKey] as? String else {
            return
        }
        if feature == "suggestedFolders" {
            mainController?.navigateToSuggestedFolders()
        }
    }

    func navigateToProfile(data: NSDictionary?, animated: Bool) {
        guard let row = data?[NavigationManager.profileRowKey] as? String else {
            mainController?.navigateToProfile(row: nil, animated: animated)
            return
        }
        switch row {
        case NavigationManager.profileRowStatsKey:
            mainController?.navigateToProfile(row: .allStats, animated: animated)
        case NavigationManager.profileRowDownloadsKey:
            mainController?.navigateToProfile(row: .downloaded, animated: animated)
        case NavigationManager.profileRowFilesKey:
            mainController?.navigateToProfile(row: .uploadedFiles, animated: animated)
        case NavigationManager.profileRowStarredKey:
            mainController?.navigateToProfile(row: .starred, animated: animated)
        case NavigationManager.profileRowBookmarksKey:
            mainController?.navigateToProfile(row: .bookmarks, animated: animated)
        case NavigationManager.profileRowListeningHistoryKey:
            mainController?.navigateToProfile(row: .listeningHistory, animated: animated)
        case NavigationManager.profileRowHelpKey:
            mainController?.navigateToProfile(row: .help, animated: animated)
        case NavigationManager.profileRowEndOfYearKey:
            // A deep link can arrive out of season, or for a user the Profile banner isn't shown to,
            // so check the same rule the banner uses before opening the stories.
            Task { @MainActor [weak self] in
                let canShowPlayback = await Playback2026.checkEligibility()
                let source: String? = data?[NavigationManager.analyticsSourceKey] as? String
                if canShowPlayback {
                    self?.mainController?.navigateToProfile(row: .playback2026Banner, source: source, animated: animated)
                } else {
                    Toast.show(L10n.playbackNotAvailable)
                }
            }
        default:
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
        navigateTo(.subscriptionRequiredPage, data: [Self.subscriptionUpgradeVCKey: controller, "source": source, "flow": flow, "context": context ?? [:]])
    }
}
