import PocketCastsServer
import UIKit

extension WhatsNewAction.Kind {
    @MainActor
    func perform() {
        switch self {
        case .createPlaylist:
            NavigationManager.shared.navigateTo(.filterAdd)
        case .openDiscover:
            NavigationManager.shared.navigateTo(.discoverPage())
        case .openFiles:
            NavigationManager.shared.navigateTo(.settingsProfile(row: .files))
        case .openNetworks:
            NavigationManager.shared.navigateTo(.discoverNetworksPage)
        case .openPlaylists:
            NavigationManager.shared.navigateTo(.filterPage())
        case .openPodcasts:
            NavigationManager.shared.navigateTo(.podcastList)
        case .openProfile:
            NavigationManager.shared.navigateTo(.settingsProfile())
        case .openSettings:
            NavigationManager.shared.navigateTo(.settingsPage())
        case .openUpNext:
            NavigationManager.shared.navigateTo(.upNextPage)
        case .openUpsell:
            guard let controller = SceneHelper.rootViewController() else { return }
            NavigationManager.shared.showUpsellView(from: controller, source: .whatsNew)
        case .openPlayback:
            NavigationManager.shared.navigateTo(.settingsProfile(row: .endOfYear, source: Playback2026Analytics.Source.whatsNew.rawValue))
        case .openLink(let url):
            UIApplication.shared.openSafariVCIfPossible(url)
        }
    }
}
