import Foundation
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils

@MainActor
class UpNextHistoryModel: ObservableObject {
    @Published var historyEntries: [UpNextHistoryManager.UpNextHistoryEntry] = []
    @Published var episodes: [BaseEpisode] = []

    private let dataManager: DataManager
    private var loadEntriesTask: Task<Void, Never>?

    init(dataManager: DataManager = DataManager.shared) {
        self.dataManager = dataManager
    }

    func loadEntries() {
        loadEntriesTask?.cancel()
        loadEntriesTask = Task {
            let entries = await Self.entries(dataManager: dataManager)
            guard !Task.isCancelled else { return }
            historyEntries = entries
        }
    }

    func loadEpisodes(for entry: Date) {
        Task {
            episodes = await Self.episodes(for: entry, dataManager: dataManager)
        }
    }

    func reAddMissingItems(entry: Date) {
        Task {
            await Self.reAddMissingItems(entry: entry, dataManager: dataManager)
        }
    }

    func createSnapshot() {
        dataManager.snapshotUpNext()
    }

    @concurrent
    nonisolated private static func entries(dataManager: DataManager) async -> [UpNextHistoryManager.UpNextHistoryEntry] {
        dataManager.upNextHistoryEntries()
    }

    @concurrent
    nonisolated private static func episodes(for entry: Date, dataManager: DataManager) async -> [BaseEpisode] {
        dataManager.upNextHistoryEpisodes(entry: entry).compactMap { dataManager.findBaseEpisode(uuid: $0) }
    }

    @concurrent
    nonisolated private static func reAddMissingItems(entry: Date, dataManager: DataManager) async {
        let episodesUuid = dataManager.upNextHistoryEpisodes(entry: entry)
        FileLog.shared.addMessage("UpNextHistory: Restoring entries from \(entry) with episodes: [\(episodesUuid.joined(separator: ","))]")
        episodesUuid.forEach { episodeUuid in
            if let episode = dataManager.findBaseEpisode(uuid: episodeUuid) {
                PlaybackManager.shared.addToUpNext(episode: episode, ignoringQueueLimit: true, userInitiated: false)
            }
        }
        PlaybackManager.shared.queue.bulkOperationDidComplete()
        PlaybackManager.shared.queue.refreshList(checkForAutoDownload: false)

        let upNextQueueCount = PlaybackManager.shared.upNextQueueCount
        FileLog.shared.addMessage("UpNextHistory: Restored Up Next Queue to \(upNextQueueCount) episodes")
    }
}
