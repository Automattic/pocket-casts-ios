import PocketCastsDataModel
import PocketCastsServer

extension PodcastFolderSearchResult {
    func navigateTo() {
        switch kind {
        case .folder:
            if let folder = DataManager.shared.findFolder(uuid: uuid) {
                NavigationManager.shared.navigateTo(.folderPage(folder))
            }
        case .podcast:
            NavigationManager.shared.navigateTo(.podcastPage(.searchResult(self), source: .search))
        }
    }
}
