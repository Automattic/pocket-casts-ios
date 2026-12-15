@testable import PocketCastsServer
@testable import PocketCastsDataModel
import XCTest
import GRDB

final class ServerPodcastManagerUpdateTests: XCTestCase {
    private var dataManager: DataManager!

    override func setUpWithError() throws {
        try super.setUpWithError()

        let dbPath = NSTemporaryDirectory().appending("\(UUID().uuidString).sqlite")
        dataManager = DataManager(dbQueue: GRDBQueue(dbPool: try DatabasePool(path: dbPath)))
    }

    override func tearDownWithError() throws {
        dataManager = nil

        try super.tearDownWithError()
    }

    func testUpdateSavesMissingAndChangedEpisodes() throws {
        let podcast = Podcast()
        podcast.uuid = "podcast-1"
        podcast.subscribed = 0
        podcast.addedDate = Date()
        dataManager.save(podcast: podcast)

        let existing = Episode()
        existing.uuid = "existing"
        existing.podcast_id = podcast.id
        existing.podcastUuid = podcast.uuid
        existing.addedDate = Date()
        existing.title = "Old title"
        existing.publishedDate = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-01-01T00:00:00Z"))
        dataManager.save(episode: existing)

        let podcastInfo: [String: Any] = [
            "podcast": [
                "episodes": [
                    ["uuid": "new-1", "title": "New 1", "published": "2026-02-01T00:00:00Z", "duration": 120.0],
                    ["uuid": "new-2", "title": "New 2", "published": "2026-03-01T00:00:00Z"],
                    ["uuid": "existing", "title": "New title", "published": "2026-01-01T00:00:00Z"],
                    ["uuid": "new-1", "title": "New 1 again", "published": "2026-02-01T00:00:00Z"]
                ]
            ]
        ]

        ServerPodcastManager(dataManager: dataManager).update(podcast: podcast, podcastInfo: podcastInfo, lastModified: nil, addMissingEpisodes: false)

        let episodes = dataManager.findEpisodesWhere(customWhere: "podcastUuid = ?", arguments: [podcast.uuid])
        XCTAssertEqual(episodes.map(\.uuid).sorted(), ["existing", "new-1", "new-2"])
        XCTAssertFalse(episodes.contains { $0.id == 0 })

        let byUuid = Dictionary(episodes.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        XCTAssertEqual(byUuid["new-1"]?.title, "New 1 again")
        XCTAssertEqual(byUuid["new-1"]?.duration, 120)
        XCTAssertEqual(byUuid["new-2"]?.title, "New 2")
        XCTAssertEqual(byUuid["existing"]?.title, "New title")
        XCTAssertEqual(byUuid["existing"]?.id, existing.id)

        XCTAssertEqual(podcast.latestEpisodeUuid, "new-2")
    }

    func testUpdateFillsMissingFileInfoOfExistingEpisodes() throws {
        let podcast = Podcast()
        podcast.uuid = "podcast-1"
        podcast.subscribed = 0
        podcast.addedDate = Date()
        dataManager.save(podcast: podcast)

        let publishedDate = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-01-01T00:00:00Z"))
        func saveEpisode(uuid: String, duration: Double, sizeInBytes: Int64, fileType: String?) {
            let episode = Episode()
            episode.uuid = uuid
            episode.podcast_id = podcast.id
            episode.podcastUuid = podcast.uuid
            episode.addedDate = Date()
            episode.title = uuid
            episode.publishedDate = publishedDate
            episode.duration = duration
            episode.sizeInBytes = sizeInBytes
            episode.fileType = fileType
            dataManager.save(episode: episode)
        }
        saveEpisode(uuid: "missing-file-info", duration: 0, sizeInBytes: 0, fileType: nil)
        saveEpisode(uuid: "has-file-info", duration: 100, sizeInBytes: 1_000, fileType: "audio/mpeg")

        let json = """
        {"podcast": {"episodes": [
            {"uuid": "missing-file-info", "title": "missing-file-info", "published": "2026-01-01T00:00:00Z", "duration": 1680, "file_size": 25000000, "file_type": "audio/mpeg"},
            {"uuid": "has-file-info", "title": "has-file-info", "published": "2026-01-01T00:00:00Z", "duration": 120, "file_size": 2000, "file_type": "video/mp4"}
        ]}}
        """
        let podcastInfo = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])

        ServerPodcastManager(dataManager: dataManager).update(podcast: podcast, podcastInfo: podcastInfo, lastModified: nil, addMissingEpisodes: false)

        let filled = try XCTUnwrap(dataManager.findEpisode(uuid: "missing-file-info"))
        XCTAssertEqual(filled.duration, 1680)
        XCTAssertEqual(filled.sizeInBytes, 25_000_000)
        XCTAssertEqual(filled.fileType, "audio/mpeg")

        let unchanged = try XCTUnwrap(dataManager.findEpisode(uuid: "has-file-info"))
        XCTAssertEqual(unchanged.duration, 100)
        XCTAssertEqual(unchanged.sizeInBytes, 1_000)
        XCTAssertEqual(unchanged.fileType, "audio/mpeg")
    }
}
