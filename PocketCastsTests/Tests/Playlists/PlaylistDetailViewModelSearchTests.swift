import PocketCastsDataModel
import XCTest
@testable import podcasts

final class PlaylistDetailViewModelSearchTests: XCTestCase {
    func testSearchQueriesOffTheMainThreadAndCapsTheResults() {
        let episodesDataManager = SearchRecordingEpisodesDataManager()
        let resultsApplied = expectation(description: "Search results applied")
        let viewModel = PlaylistDetailViewModel(
            playlist: EpisodeFilter.makeDefault(),
            episodesDataManager: episodesDataManager,
            onChange: { _, _, _ in
                XCTAssertTrue(Thread.isMainThread)
                resultsApplied.fulfill()
            },
            onButtonTapped: { _ in }
        )

        viewModel.searchEpisodes(for: "news")

        wait(for: [resultsApplied], timeout: 5)
        XCTAssertEqual(episodesDataManager.queries.map(\.search), ["news"])
        XCTAssertEqual(episodesDataManager.queries.map(\.limit), [Constants.Limits.maxFilterItems])
        XCTAssertEqual(episodesDataManager.queries.map(\.isMainThread), [false])
    }
}

private final class SearchRecordingEpisodesDataManager: EpisodesDataManager {
    struct Query {
        let search: String?
        let limit: Int
        let isMainThread: Bool
    }

    private let lock = NSLock()
    private var _queries: [Query] = []

    var queries: [Query] {
        lock.withLock { _queries }
    }

    override func playlistEpisodes(
        for playlist: EpisodeFilter,
        limit: Int = Constants.Limits.maxFilterItems,
        shouldShowArchived: Bool = false,
        search: String? = nil
    ) -> [ListEpisode] {
        lock.withLock {
            _queries.append(Query(search: search, limit: limit, isMainThread: Thread.isMainThread))
        }
        let episode = Episode()
        episode.uuid = UUID().uuidString
        episode.title = "News"
        return [ListEpisode(episode: episode, tintColor: .black)]
    }
}
