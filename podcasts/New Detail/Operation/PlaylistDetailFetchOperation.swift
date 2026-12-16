import Foundation
import PocketCastsDataModel

class PlaylistDetailFetchOperation: Operation, @unchecked Sendable {
    typealias CompletionHandler = ([ListEpisode], Int) -> Void

    private let episodesDataManager: EpisodesDataManager
    private let dataManager: DataManager
    private let playlist: EpisodeFilter
    private let completion: CompletionHandler
    private let shouldShowArchived: Bool
    private let searchTerm: String?

    init(
        dataManager: DataManager = .shared,
        episodesDataManager: EpisodesDataManager = .init(),
        playlist: EpisodeFilter,
        shouldShowArchived: Bool = false,
        searchTerm: String? = nil,
        completion: @escaping CompletionHandler
    ) {
        self.dataManager = dataManager
        self.episodesDataManager = episodesDataManager
        self.playlist = playlist
        self.shouldShowArchived = shouldShowArchived
        self.searchTerm = searchTerm
        self.completion = completion

        super.init()
    }

    override func main() {
        autoreleasepool {
            if self.isCancelled { return }

            let newData = episodesDataManager.playlistEpisodes(for: playlist, shouldShowArchived: shouldShowArchived, search: searchTerm)

            let archivedEpisodesCount = loadArchivedEpisodesCount(hasEpisodes: !newData.isEmpty)

            if self.isCancelled { return }

            DispatchQueue.main.sync { [weak self] in
                guard let strongSelf = self else { return }
                if strongSelf.isCancelled { return }

                strongSelf.completion(newData, archivedEpisodesCount)
            }
        }
    }

    private func loadArchivedEpisodesCount(hasEpisodes: Bool) -> Int {
        guard searchTerm == nil, playlist.manual || !hasEpisodes else { return 0 }

        return dataManager.playlistArchivedEpisodeCount(
            for: playlist,
            episodeUuidToAdd: playlist.episodeUuidToAddToQueries()
        )
    }
}
