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
            if searchUsingDateIndex() { return }

            if let episodes = search(limit: Constants.Limits.maxFilterItems, usesDateIndexForSorting: false, deadline: nil) {
                deliver(episodes)
            }
        }
    }

    /// Returns `true` once it has delivered all the matches.
    private func searchUsingDateIndex() -> Bool {
        guard PlaylistQueryBuilder.sortsUsingDateIndex(playlist) else { return false }

        let start = ContinuousClock.now
        guard let firstPage = search(limit: Self.firstPageSize, usesDateIndexForSorting: true, deadline: start + .milliseconds(100)) else {
            return false
        }
        let firstPageDuration = start.duration(to: .now)
        deliver(firstPage)
        if firstPage.count < Self.firstPageSize { return true }

        let timeLimit = Duration.milliseconds(250)
        guard firstPageDuration * (Constants.Limits.maxFilterItems / Self.firstPageSize) < timeLimit,
              let episodes = search(limit: Constants.Limits.maxFilterItems, usesDateIndexForSorting: true, deadline: ContinuousClock.now + timeLimit) else {
            return false
        }
        deliver(episodes)
        return true
    }

    private func search(limit: Int, usesDateIndexForSorting: Bool, deadline: ContinuousClock.Instant?) -> [ListEpisode]? {
        if isCancelled { return nil }

        return episodesDataManager.playlistEpisodes(
            for: playlist,
            limit: limit,
            search: searchTerm,
            usesDateIndexForSorting: usesDateIndexForSorting,
            interruptingWhen: { [unowned self] in
                isCancelled || deadline.map { .now >= $0 } ?? false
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
