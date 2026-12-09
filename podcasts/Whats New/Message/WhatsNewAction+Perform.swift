import PocketCastsServer
import UIKit

extension WhatsNewAction.Kind {
    @MainActor
    func perform() {
        switch self {
        case .createPlaylist:
            NavigationManager.shared.navigateTo(.filterAdd, data: nil)
        case .openDiscover:
            NavigationManager.shared.navigateTo(.discoverPage, data: nil)
        case .openFiles:
            NavigationManager.shared.navigateTo(.settingsProfile, data: [NavigationManager.profileRowKey: NavigationManager.profileRowFilesKey])
        case .openNetworks:
            NavigationManager.shared.navigateTo(.discoverNetworksPage, data: nil)
        case .openPlaylists:
            NavigationManager.shared.navigateTo(.filterPage, data: nil)
        case .openPodcasts:
            NavigationManager.shared.navigateTo(.podcastList, data: nil)
        case .openProfile:
            NavigationManager.shared.navigateTo(.settingsProfile, data: nil)
        case .openSettings:
            NavigationManager.shared.navigateTo(.settingsPage, data: nil)
        case .openUpNext:
            NavigationManager.shared.navigateTo(.upNextPage, data: nil)
        case .openUpsell:
            guard let controller = SceneHelper.rootViewController() else { return }
            NavigationManager.shared.showUpsellView(from: controller, source: .whatsNew)
        case .openPlayback:
            NavigationManager.shared.navigateTo(.settingsProfile, data: [NavigationManager.profileRowKey: NavigationManager.profileRowEndOfYearKey, NavigationManager.analyticsSourceKey: Playback2026Analytics.Source.whatsNew.rawValue])
        case .openLink(let url):
            UIApplication.shared.openSafariVCIfPossible(url)
        }
    }
}
