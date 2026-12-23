import Foundation
import PocketCastsDataModel

@MainActor @Observable
class FolderCardViewModel {

    var folder: Folder
    let dataManager: DataManager

    var topPodcastsUuids: [String] = []

    init(folder: Folder, dataManager: DataManager = DataManager.shared) {
        self.folder = folder
        self.dataManager = dataManager
    }

    func load() {
        Task { [weak self, dataManager, folder] in
            let podcastUuids = await Self.loadTopPodcastsUuids(in: folder, using: dataManager)
            self?.topPodcastsUuids = podcastUuids
        }
    }

    @concurrent private static func loadTopPodcastsUuids(in folder: Folder, using dataManager: DataManager) async -> [String] {
        dataManager.topPodcastsUuidInFolder(folder: folder)
    }
}
