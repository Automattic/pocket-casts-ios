import PocketCastsDataModel
import PocketCastsServer

extension PodcastFolderSearchResult {
    func navigateTo() {
        switch kind {
        case .folder:
            NavigationManager.shared.navigateTo(.folderPage, data: [NavigationManager.folderKey: DataManager.shared.findFolder(uuid: uuid) as Any])
        case .podcast:
            NavigationManager.shared.navigateTo(.podcastPage, data: [NavigationManager.podcastKey: self, NavigationManager.podcastSourceKey: PodcastScreenSource.search])
        }
    }
}
