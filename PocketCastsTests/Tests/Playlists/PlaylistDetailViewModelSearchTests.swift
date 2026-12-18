import PocketCastsDataModel
import PocketCastsUtils
import XCTest
@testable import podcasts

final class PlaylistDetailViewModelSearchTests: XCTestCase {
    func testSearchQueriesOffTheMainThread() {
        let episodesDataManager = SearchRecordingEpisodesDataManager { _ in 1 }

        let changes = search(for: "news", expectedChanges: 1, episodesDataManager: episodesDataManager)

        XCTAssertEqual(changes, [true])
        XCTAssertEqual(episodesDataManager.queries.map(\.search), ["news"])
        XCTAssertEqual(episodesDataManager.queries.map(\.limit), [PlaylistSearchOperation.firstPageSize])
        XCTAssertEqual(episodesDataManager.queries.map(\.isMainThread), [false])
    }

    func testSearchShowsTheFirstPageBeforeAllResults() {
        let episodesDataManager = SearchRecordingEpisodesDataManager { query in query.limit }

        search(for: "news", expectedChanges: 2, episodesDataManager: episodesDataManager)

        XCTAssertEqual(episodesDataManager.queries.map(\.limit), [PlaylistSearchOperation.firstPageSize, Constants.Limits.maxFilterItems])
        XCTAssertEqual(episodesDataManager.queries.map(\.usesDateIndexForSorting), [true, true])
    }

    func testSearchScansAllEpisodesWhenTheFirstPageTakesTooLong() {
        let episodesDataManager = SearchRecordingEpisodesDataManager { query in
            query.usesDateIndexForSorting ? nil : 3
        }

        search(for: "news", expectedChanges: 1, episodesDataManager: episodesDataManager)

        XCTAssertEqual(episodesDataManager.queries.map(\.limit), [PlaylistSearchOperation.firstPageSize, Constants.Limits.maxFilterItems])
        XCTAssertEqual(episodesDataManager.queries.map(\.usesDateIndexForSorting), [true, false])
    }

    @discardableResult
    private func search(for term: String, expectedChanges: Int, episodesDataManager: EpisodesDataManager) -> [Bool] {
        let resultsApplied = expectation(description: "Search results applied")
        resultsApplied.expectedFulfillmentCount = expectedChanges
        var changes: [Bool] = []
        let viewModel = PlaylistDetailViewModel(
            playlist: EpisodeFilter.makeDefault(),
            episodesDataManager: episodesDataManager,
            onChange: { _, _, _ in
                changes.append(Thread.isMainThread)
                resultsApplied.fulfill()
            },
            onButtonTapped: { _ in }
        )

        viewModel.searchEpisodes(for: term)

        wait(for: [resultsApplied], timeout: 5)
        return changes
    }
}

private final class SearchRecordingEpisodesDataManager: EpisodesDataManager {
    struct Query {
        let search: String
        let limit: Int
        let usesDateIndexForSorting: Bool
        let isMainThread: Bool
    }

    private let recordedQueries = Mutex<[Query]>([])
    private let resultCount: (Query) -> Int?

    var queries: [Query] {
        recordedQueries.value
    }

    init(resultCount: @escaping (Query) -> Int?) {
        self.resultCount = resultCount
        super.init()
    }

    override func playlistEpisodes(
        for playlist: EpisodeFilter,
        limit: Int,
        search: String,
        usesDateIndexForSorting: Bool,
        interruptingWhen shouldInterrupt: @escaping () -> Bool
    ) -> [ListEpisode]? {
        let query = Query(search: search, limit: limit, usesDateIndexForSorting: usesDateIndexForSorting, isMainThread: Thread.isMainThread)
        recordedQueries.withLock { $0.append(query) }
        return resultCount(query).map { count in
            (0..<count).map { index in
                let episode = Episode()
                episode.uuid = "episode-\(index)"
                episode.title = "News \(index)"
                return ListEpisode(episode: episode, tintColor: .black)
            }
        }
    }
}
