import Foundation
import PocketCastsDataModel
import PocketCastsServer

@MainActor
class FolderHistoryModel: ObservableObject {
    @Published var historyEntries: [FolderHistoryManager.PodcastFoldersHistoryEntry] = []
    @Published var podcastsAndFolders: [(Podcast, Folder)] = []

    private let dataManager: DataManager

    init(dataManager: DataManager = DataManager.shared) {
        self.dataManager = dataManager
    }

    func loadEntries() {
        Task {
            historyEntries = await Self.entries(dataManager: dataManager)
        }
    }

    func loadFoldersHistory(for entry: Date) {
        Task {
            podcastsAndFolders = await Self.podcastsAndFolders(for: entry, dataManager: dataManager)
        }
    }

    func restore() {
        podcastsAndFolders.forEach { podcast, folder in
            podcast.folderUuid = folder.uuid
            podcast.syncStatus = SyncStatus.notSynced.rawValue
            dataManager.save(podcast: podcast)
            NotificationCenter.default.post(name: Constants.Notifications.folderChanged, object: folder.uuid)
        }
        RefreshManager.shared.refreshPodcasts(forceEvenIfRefreshedRecently: true)
        Toast.show(L10n.restoreFoldersSuccess)
    }

    @concurrent
    nonisolated private static func entries(dataManager: DataManager) async -> [FolderHistoryManager.PodcastFoldersHistoryEntry] {
        dataManager.foldersHistoryEntries()
    }

    @concurrent
    nonisolated private static func podcastsAndFolders(for entry: Date, dataManager: DataManager) async -> [(Podcast, Folder)] {
        dataManager.folderHistory(entry: entry).compactMap {
            if let podcast = dataManager.findPodcast(uuid: $0.key),
               let folder = dataManager.findFolder(uuid: $0.value) {
                return (podcast, folder)
            }

            return nil
        }
    }
}
