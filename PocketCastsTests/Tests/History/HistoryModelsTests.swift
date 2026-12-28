import Combine
import GRDB
import PocketCastsUtils
import XCTest
@testable import PocketCastsDataModel
@testable import podcasts

@MainActor
final class HistoryModelsTests: XCTestCase {
    private var databaseFolder: URL!
    private var dataManager: DataManager!
    private var historyReads: HistoryReads!

    override func setUp() async throws {
        try await super.setUp()

        databaseFolder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: databaseFolder, withIntermediateDirectories: true)

        let historyReads = HistoryReads()
        var configuration = Configuration()
        configuration.prepareDatabase { db in
            db.trace(options: .statement) { historyReads.record(sql: "\($0)") }
        }
        let dbPool = try DatabasePool(path: databaseFolder.appendingPathComponent("db.sqlite3").path, configuration: configuration)
        dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))
        self.historyReads = historyReads
    }

    override func tearDown() async throws {
        try dataManager.dbQueue.dbPool.close()
        try FileManager.default.removeItem(at: databaseFolder)
        try await super.tearDown()
    }

    func testUpNextHistoryIsReadOffTheMainThread() async throws {
        let uuids = ["episode-c", "episode-a", "episode-b"]
        for (index, uuid) in uuids.enumerated() {
            let episode = Episode()
            episode.uuid = uuid
            episode.podcastUuid = "podcast"
            episode.addedDate = Date()
            dataManager.save(episode: episode)

            let playlistEpisode = PlaylistEpisode()
            playlistEpisode.episodeUuid = uuid
            playlistEpisode.podcastUuid = "podcast"
            playlistEpisode.title = uuid
            playlistEpisode.episodePosition = Int32(index)
            dataManager.save(playlistEpisode: playlistEpisode)
        }

        let model = UpNextHistoryModel(dataManager: dataManager)
        model.createSnapshot()
        model.loadEntries()
        await waitForValue(of: model.$historyEntries)
        let entry = try XCTUnwrap(model.historyEntries.first)
        XCTAssertEqual(model.historyEntries.map(\.episodeCount), [uuids.count])

        model.loadEpisodes(for: entry.date)
        await waitForValue(of: model.$episodes)
        XCTAssertEqual(model.episodes.map(\.uuid), uuids)

        XCTAssertEqual(historyReads.onMainThread, [false, false])
    }

    func testFolderHistoryIsReadOffTheMainThread() async throws {
        let podcast = Podcast()
        podcast.uuid = "podcast"
        podcast.subscribed = 1
        podcast.addedDate = Date()
        dataManager.save(podcast: podcast)

        let folder = Folder()
        folder.uuid = "folder"
        folder.name = "Folder"
        dataManager.save(folder: folder)

        dataManager.snapshot(podcastsAndFolders: [podcast.uuid: folder.uuid])

        let model = FolderHistoryModel(dataManager: dataManager)
        model.loadEntries()
        await waitForValue(of: model.$historyEntries)
        let entry = try XCTUnwrap(model.historyEntries.first)
        XCTAssertEqual(model.historyEntries.map(\.changesCount), [1])

        model.loadFoldersHistory(for: entry.date)
        await waitForValue(of: model.$podcastsAndFolders)
        XCTAssertEqual(model.podcastsAndFolders.map(\.0.uuid), [podcast.uuid])
        XCTAssertEqual(model.podcastsAndFolders.map(\.1.uuid), [folder.uuid])

        XCTAssertEqual(historyReads.onMainThread, [false, false])
    }

    private func waitForValue<Value>(of publisher: Published<[Value]>.Publisher) async {
        let loaded = expectation(description: "The model publishes the loaded values")
        let cancellable = publisher.first(where: { !$0.isEmpty }).receive(on: DispatchQueue.main).sink { _ in loaded.fulfill() }
        await fulfillment(of: [loaded], timeout: 5)
        cancellable.cancel()
    }
}

/// Records whether each read of a history table ran on the main thread.
private final class HistoryReads: Sendable {
    private let reads = Mutex<[Bool]>([])

    var onMainThread: [Bool] {
        reads.withLock { $0 }
    }

    func record(sql: String) {
        guard sql.hasPrefix("SELECT"), sql.contains("FROM PlaylistEpisodeHistory") || sql.contains("FROM PodcastFoldersHistory") else { return }
        let isMainThread = Thread.isMainThread
        reads.withLock { $0.append(isMainThread) }
    }
}
