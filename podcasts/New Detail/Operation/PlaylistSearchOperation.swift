import Foundation
import PocketCastsDataModel

/// Searches a playlist's episodes and delivers the results on the main thread: first a page of
/// the newest matches if SQLite finds them quickly, then all of them.
class PlaylistSearchOperation: Operation, @unchecked Sendable {
    typealias ResultsHandler = ([ListEpisode]) -> Void

    static let firstPageSize = 50

    private let episodesDataManager: EpisodesDataManager
    private let playlist: EpisodeFilter
    private let searchTerm: String
    private let onResults: ResultsHandler

    init(
        episodesDataManager: EpisodesDataManager = .init(),
        playlist: EpisodeFilter,
        searchTerm: String,
        onResults: @escaping ResultsHandler
    ) {
        self.episodesDataManager = episodesDataManager
        self.playlist = playlist
        self.searchTerm = searchTerm
        self.onResults = onResults

        super.init()
    }

    override func main() {
        autoreleasepool {
            if isCancelled { return }

            if PlaylistQueryBuilder.sortsUsingDateIndex(playlist) {
                let start = DispatchTime.now()
                if let firstPage = search(limit: Self.firstPageSize, usesDateIndexForSorting: true, timeLimit: 0.1) {
                    let firstPageDuration = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000
                    deliver(firstPage)
                    if firstPage.count < Self.firstPageSize { return }

                    let estimatedDuration = firstPageDuration * Double(Constants.Limits.maxFilterItems / Self.firstPageSize)
                    if estimatedDuration < 0.25, let episodes = search(limit: Constants.Limits.maxFilterItems, usesDateIndexForSorting: true, timeLimit: 0.25) {
                        deliver(episodes)
                        return
                    }
                }
            }

            if isCancelled { return }

            if let episodes = search(limit: Constants.Limits.maxFilterItems, usesDateIndexForSorting: false, timeLimit: nil) {
                deliver(episodes)
            }
        }
    }

    private func search(limit: Int, usesDateIndexForSorting: Bool, timeLimit: TimeInterval?) -> [ListEpisode]? {
        let deadline = timeLimit.map { DispatchTime.now() + $0 }
        return episodesDataManager.playlistEpisodes(
            for: playlist,
            limit: limit,
            search: searchTerm,
            usesDateIndexForSorting: usesDateIndexForSorting,
            interruptingWhen: { [unowned self] in
                isCancelled || deadline.map { DispatchTime.now() >= $0 } == true
            }
        )
    }

    private func deliver(_ episodes: [ListEpisode]) {
        if isCancelled { return }

        DispatchQueue.main.sync {
            if isCancelled { return }
            onResults(episodes)
        }
    }
}
