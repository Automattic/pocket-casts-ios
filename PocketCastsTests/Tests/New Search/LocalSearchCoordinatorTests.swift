import GRDB
import XCTest
@testable import PocketCastsDataModel
@testable import podcasts

@MainActor
final class LocalSearchCoordinatorTests: XCTestCase {
    func testDatabaseWorkRunsOffTheMainThread() async throws {
        let databaseFolder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: databaseFolder, withIntermediateDirectories: true)
        let dbPool = try DatabasePool(path: databaseFolder.appendingPathComponent("db.sqlite3").path)
        defer {
            try? dbPool.close()
            try? FileManager.default.removeItem(at: databaseFolder)
        }
        let dataManager = ThreadRecordingDataManager(dbQueue: GRDBQueue(dbPool: dbPool))
        let episode = Episode()
        episode.uuid = "episode"
        episode.podcastUuid = "podcast"
        episode.title = "Episode"
        dataManager.episode = episode

        let coordinator = LocalSearchCoordinator(playlist: EpisodeFilter(), dataManager: dataManager)

        await coordinator.refreshPlaylistEpisodes()

        coordinator.preloadEpisodes(for: Podcast())
        await waitUntil { !coordinator.isSearchInFlight }
        XCTAssertEqual(coordinator.episodes.map(\.uuid), ["episode"])

        coordinator.handleAddEpisode(try XCTUnwrap(coordinator.episodes.first))
        await waitUntil { coordinator.addedEpisodeCount == 1 }
        XCTAssertTrue(coordinator.episodes.isEmpty)

        XCTAssertEqual(dataManager.calls.map(\.name), ["playlistEpisodes", "allEpisodes", "findEpisode", "add"])
        XCTAssertEqual(dataManager.calls.filter(\.isMainThread).map(\.name), [])
    }

    private func waitUntil(_ condition: () -> Bool) async {
        let deadline = Date.now.addingTimeInterval(5)
        while !condition(), Date.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition())
    }
}

private final class ThreadRecordingDataManager: DataManager {
    var episode: Episode?

    private let lock = NSLock()
    private var _calls: [(name: String, isMainThread: Bool)] = []

    var calls: [(name: String, isMainThread: Bool)] {
        lock.withLock { _calls }
    }

    private func record(_ name: String = #function) {
        let name = String(name.prefix { $0 != "(" })
        let isMainThread = Thread.isMainThread
        lock.withLock { _calls.append((name, isMainThread)) }
    }

    override func playlistEpisodes(for playlist: EpisodeFilter, limit: Int? = nil, sortType: PlaylistSort? = nil) -> [Episode] {
        record()
        return []
    }

    override func allEpisodes(forPodcastId id: Int64) -> [Episode] {
        record()
        return episode.map { [$0] } ?? []
    }

    override func findEpisode(uuid: String) -> Episode? {
        record()
        return episode
    }

    override func add(episodes: [Episode], to playlist: EpisodeFilter) -> Bool {
        record()
        return true
    }

    override func save(playlist: EpisodeFilter) {}
}
