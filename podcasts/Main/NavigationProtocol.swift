import Foundation
import PocketCastsDataModel
import PocketCastsServer
import UIKit

protocol NavigationProtocol: AnyObject {
    func navigateToPodcastList(_ animated: Bool)
    func navigateToPodcast(_ podcast: Podcast, source: PodcastScreenSource)
    func navigateToPodcastInfo(_ podcastInfo: PodcastInfo, source: PodcastScreenSource)
    func navigateTo(podcast searchResult: PodcastFolderSearchResult, source: PodcastScreenSource)

    func navigateToFolder(_ folder: Folder, popToRootViewController: Bool)
    func navigateToSuggestedFolders()

    func navigateToEpisode(_ episodeUuid: String, podcastUuid: String?, timestamp: TimeInterval?)

    func navigateToDiscover(_ animated: Bool)
    func navigateToDiscover(category: String, animated: Bool)
    func navigateToDiscover(listID: String, animated: Bool)
    func navigateToDiscoverNetworks(_ animated: Bool)

    func navigateToProfile(row: ProfileViewController.TableRow?, animated: Bool)

    func navigateToProfile(row: ProfileViewController.TableRow?, source: String?, animated: Bool)

    func navigateToFilter(_ filter: EpisodeFilter?, animated: Bool)
    func navigateToAddFilter()
    func presentManualPlaylistsChooser(for episode: Episode, rootViewController: UIViewController?, source: String)

    func navigateToUpNext(_ animated: Bool)

    func navigateToFiles()
    func navigateToAddCustom(_ fileURL: URL)

    func showSubscriptionCancelledAcknowledge()
    func showSubscriptionRequired(_ upgradeRootViewController: UIViewController, source: PlusUpgradeViewSource, context: OnboardingFlow.Context?, flow: OnboardingFlow.Flow)
    func showPlusMarketingPage()
    func showSettings(row: SettingsViewController.TableRow?)
    func showSettingsAppearance(showThemeSelection: Bool)
    func showPromotionPage(promoCode: String?)
    func showPromotionFinishedAcknowledge()
    func showHeadphoneSettings()
    func showGeneralSettings(row: GeneralSettingsViewController.TableRow?)
    func showRedeemGuestPass(url: URL)

    func showSignUp()
    func showSupporterSignIn(podcastInfo: PodcastInfo)
    func showSupporterSignIn(bundleUuid: String)
    func showSupporterBundleDetails(bundleUuid: String?)
    func showTermsOfUse()
    func showPrivacyPolicy()

    func showWhatsNew(whatsNewInfo: WhatsNewInfo)

    func showApproveDevice(code: String?)

    func showInSafariViewController(urlString: String)

    func showEndOfYearStories()
    func dismissPresentedViewController(completion: (() -> Void)?)
    func dismissSettingsSheet()
    func showOnboardingFlow(flow: OnboardingFlow.Flow?, source: PlusUpgradeViewSource?)
    func showNotificationsPermissions(isNewAccount: Bool)
}
