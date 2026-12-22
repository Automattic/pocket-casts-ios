@testable import PocketCastsServer
@testable import PocketCastsDataModel
@testable import PocketCastsUtils
import XCTest
import GRDB
import SwiftProtobuf

final class SyncTaskManualPlaylistTests: XCTestCase {
    private var dataManager: DataManager!
    private var syncTask: SyncTask!

    override func setUp() {
        dataManager = DataManager(dbQueue: GRDBQueue(dbPool: try! DatabasePool(path: NSTemporaryDirectory().appending("\(UUID().uuidString).sqlite"))))
        syncTask = SyncTask(dataManager: dataManager)
    }

    override func tearDown() {
        FeatureFlagMock().reset()
    }

    func testChangedFiltersIncludesManualEpisodesAndFlag() {
        // Seed episodes used by the manual playlist
        let e1 = Episode()
        e1.uuid = "m-1"
        e1.podcastUuid = "p-1"
        e1.podcast_id = 1
        e1.title = "Ep 1"
        e1.downloadUrl = "http://example.com/1.mp3"
        e1.addedDate = Date(timeIntervalSince1970: 100)
        dataManager.save(episode: e1)

        let e2 = Episode()
        e2.uuid = "m-2"
        e2.podcastUuid = "p-2"
        e2.podcast_id = 2
        e2.title = "Ep 2"
        e2.downloadUrl = "http://example.com/2.mp3"
        e2.addedDate = Date(timeIntervalSince1970: 200)
        dataManager.save(episode: e2)

        // Add a manual playlist with the seeded episodes
        let filter = EpisodeFilter()
        filter.uuid = "playlist-1"
        filter.playlistName = "Manual"
        filter.manual = true
        filter.sortType = PlaylistSort.dragAndDrop.rawValue
        filter.syncStatus = SyncStatus.notSynced.rawValue
        dataManager.save(playlist: filter)
        let episodes = [e1, e2]
        dataManager.add(episodes: episodes, to: filter)

        let records = syncTask.changedPlaylists()
        let playlistRecords = records?.compactMap { $0.record }.compactMap { record -> Api_SyncUserPlaylist? in
            if case let .playlist(p) = record { return p }
            return nil
        }

        XCTAssertEqual(playlistRecords?.count, 1)
        let playlist = try! XCTUnwrap(playlistRecords?.first)

        // Episodes should be present and ordered
        XCTAssertEqual(playlist.episodes.count, 2)
        episodes.forEach { episode in
            let hasEpisode = playlist.episodes.contains(where: { playlistEpisode in
                playlistEpisode.episode == episode.uuid
            })
            XCTAssertTrue(hasEpisode)
        }
        XCTAssertEqual(playlist.episodeOrder, [e1.uuid, e2.uuid])
        XCTAssertTrue(playlist.manual.value)
    }

    func testManualPlaylistSyncOverridesSortTypeToDragAndDrop() {
        // Seed episodes that would be sorted differently if playlist.sortType was honored
        let older = Episode()
        older.uuid = "manual-old"
        older.podcastUuid = "pod-old"
        older.podcast_id = 1
        older.title = "Old Episode"
        older.downloadUrl = "http://example.com/old.mp3"
        older.addedDate = Date(timeIntervalSince1970: 1)
        older.publishedDate = Date(timeIntervalSince1970: 1)
        dataManager.save(episode: older)

        let newer = Episode()
        newer.uuid = "manual-new"
        newer.podcastUuid = "pod-new"
        newer.podcast_id = 2
        newer.title = "New Episode"
        newer.downloadUrl = "http://example.com/new.mp3"
        newer.addedDate = Date(timeIntervalSince1970: 2)
        newer.publishedDate = Date(timeIntervalSince1970: 2)
        dataManager.save(episode: newer)

        let playlist = EpisodeFilter()
        playlist.uuid = "manual-sort-override"
        playlist.playlistName = "Manual Needs Override"
        playlist.manual = true
        playlist.sortType = PlaylistSort.newestToOldest.rawValue
        playlist.syncStatus = SyncStatus.notSynced.rawValue
        dataManager.save(playlist: playlist)
        dataManager.add(episodes: [older, newer], to: playlist)

        let records = syncTask.changedPlaylists()
        let playlistRecords = records?.compactMap { $0.record }.compactMap { record -> Api_SyncUserPlaylist? in
            if case let .playlist(p) = record { return p }
            return nil
        }

        let syncedPlaylist = try! XCTUnwrap(playlistRecords?.first)
        XCTAssertEqual(syncedPlaylist.sortType.value, PlaylistSort.newestToOldest.rawValue)
        XCTAssertEqual(syncedPlaylist.episodeOrder, [older.uuid, newer.uuid])
        XCTAssertEqual(syncedPlaylist.episodes.map(\.episode), [older.uuid, newer.uuid])
    }

    func testEpisodeFromServerPlaylistEpisodeCreatesEpisode() {
        // Prepare a proto playlist episode
        var proto = Api_SyncPlaylistEpisode()
        proto.episode = "uuid-123"
        proto.podcast = "pod-123"
        proto.added = Google_Protobuf_Int64Value(123_000) // milliseconds
        proto.title.value = "Title"
        proto.url.value = "http://example.com/ep.mp3"

        let episode = Episode(proto)

        XCTAssertEqual(episode.uuid, "uuid-123")
        XCTAssertEqual(episode.podcastUuid, "pod-123")
        XCTAssertEqual(episode.title, "Title")
        XCTAssertEqual(episode.downloadUrl, "http://example.com/ep.mp3")
        XCTAssertEqual(episode.addedDate?.timeIntervalSince1970, 123_000)
    }

    func testProcessServerDataAddsMissingEpisodesFromPlaylist() {
        FailingURLProtocol.requestCount = 0
        URLProtocol.registerClass(FailingURLProtocol.self)
        defer { URLProtocol.unregisterClass(FailingURLProtocol.self) }

        // One existing episode, one missing
        let existing = Episode()
        existing.uuid = "exist-1"
        existing.podcastUuid = "p1"
        existing.podcast_id = 1
        existing.title = "Existing"
        existing.addedDate = Date()
        existing.playingStatus = PlayingStatus.notPlayed.rawValue
        existing.episodeStatus = DownloadStatus.notDownloaded.rawValue
        dataManager.save(episode: existing)

        // Build a playlist record containing both
        var playlist = Api_SyncUserPlaylist()
        playlist.originalUuid = "pl-1"
        playlist.uuid = "pl-1"
        playlist.title.value = "Server PL"
        playlist.manual = false // ensure importFilter path runs
        playlist.episodeOrder = ["exist-1", "miss-2"]

        var missProto = Api_SyncPlaylistEpisode()
        missProto.episode = "miss-2"
        missProto.podcast = "p2"
        missProto.title.value = "Missing from DB"
        missProto.url.value = "http://example.com/missing.mp3"
        missProto.added = Google_Protobuf_Int64Value(456_000)
        playlist.episodes = [
            {
                var p = Api_SyncPlaylistEpisode()
                p.episode = existing.uuid
                p.podcast = existing.podcastUuid
                return p
            }(),
            missProto
        ]

        var record = Api_Record()
        record.playlist = playlist

        var response = Api_SyncUpdateResponse()
        response.records = [record]

        syncTask.processServerData(response: response)

        // Missing episode should be added
        let added = dataManager.findEpisode(uuid: "miss-2")
        XCTAssertNotNil(added)
        XCTAssertEqual(added?.podcastUuid, "p2")
        XCTAssertEqual(added?.title, "Missing from DB")
        XCTAssertEqual(added?.downloadUrl, "http://example.com/missing.mp3")
        XCTAssertEqual(added?.addedDate?.timeIntervalSince1970, 456_000)
        XCTAssertFalse(added?.wasDeleted ?? true)

        let persistedExisting = dataManager.findEpisode(uuid: existing.uuid)
        XCTAssertNotNil(persistedExisting)
        XCTAssertFalse(persistedExisting?.wasDeleted ?? true)

        XCTAssertGreaterThanOrEqual(FailingURLProtocol.requestCount, 1)
    }

    func testMissingPlaylistEpisodeIsAvailableWhenServerHasIt() throws {
        let syncTask = makeSyncTask { _ in (200, #"{"podcast":{"uuid":"p2","title":"Podcast","episodes":[{"uuid":"miss-2","title":"Real title","published":"2026-08-25T01:00:00Z","duration":4227}]}}"#) }

        syncTask.processServerData(response: makeResponse(episodeUuid: "miss-2", podcastUuid: "p2"))

        let episode = try XCTUnwrap(dataManager.findEpisode(uuid: "miss-2"))
        XCTAssertEqual(episode.title, "Real title")
        XCTAssertFalse(episode.wasDeleted)
    }

    func testMissingPlaylistEpisodeIsDeletedOnlyWhenServerConfirmsIt() throws {
        let cases: [(uuid: String, statusCode: Int, body: String, wasDeleted: Bool)] = [
            ("no-episode", 200, #"{"episode_count":0,"podcast":{"uuid":"p2","title":"Podcast"}}"#, true),
            ("no-podcast", 404, "", true),
            ("server-error", 500, #"{"podcast":{"uuid":"p2"}}"#, false),
            ("not-json", 200, "<html></html>", false)
        ]

        for testCase in cases {
            let syncTask = makeSyncTask { _ in (testCase.statusCode, testCase.body) }

            syncTask.processServerData(response: makeResponse(episodeUuid: testCase.uuid, podcastUuid: "p2"))

            let episode = try XCTUnwrap(dataManager.findEpisode(uuid: testCase.uuid))
            XCTAssertEqual(episode.wasDeleted, testCase.wasDeleted, testCase.uuid)
        }
    }

    func testRecheckRestoresEpisodesTheServerHas() throws {
        let suiteName = "SyncTaskManualPlaylistTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        for uuid in ["available", "gone"] {
            let episode = Episode()
            episode.uuid = uuid
            episode.podcastUuid = "p1"
            episode.addedDate = Date()
            episode.wasDeleted = true
            dataManager.save(episode: episode)
        }

        makeSyncTask { _ in (500, "") }.recheckUnavailableEpisodesIfNeeded(defaults: defaults)
        XCTAssertEqual(dataManager.findEpisode(uuid: "available")?.wasDeleted, true)

        let syncTask = makeSyncTask { request in
            let episodes = request.url?.lastPathComponent == "available" ? #"[{"uuid":"available","title":"Title","published":"2026-08-25T01:00:00Z"}]"# : "[]"
            return (200, #"{"podcast":{"uuid":"p1","title":"Podcast","episodes":\#(episodes)}}"#)
        }
        syncTask.recheckUnavailableEpisodesIfNeeded(defaults: defaults)
        XCTAssertEqual(dataManager.findEpisode(uuid: "available")?.wasDeleted, false)
        XCTAssertEqual(dataManager.findEpisode(uuid: "gone")?.wasDeleted, true)

        let requestCount = StubURLProtocol.requestCount
        syncTask.recheckUnavailableEpisodesIfNeeded(defaults: defaults)
        XCTAssertEqual(StubURLProtocol.requestCount, requestCount)
    }

    private func makeSyncTask(answer: @escaping (URLRequest) -> (statusCode: Int, body: String)) -> SyncTask {
        StubURLProtocol.reset()
        StubURLProtocol.requestHandler = { request in
            let (statusCode, body) = answer(request)
            let response = try XCTUnwrap(HTTPURLResponse(url: XCTUnwrap(request.url), statusCode: statusCode, httpVersion: nil, headerFields: nil))
            return (response, Data(body.utf8))
        }
        addTeardownBlock { StubURLProtocol.reset() }

        let serverPodcastManager = ServerPodcastManager(dataManager: dataManager, urlConnection: URLConnection(handler: StubURLProtocol.session()))
        return SyncTask(dataManager: dataManager, serverPodcastManager: serverPodcastManager)
    }

    private func makeResponse(episodeUuid: String, podcastUuid: String) -> Api_SyncUpdateResponse {
        var episode = Api_SyncPlaylistEpisode()
        episode.episode = episodeUuid
        episode.podcast = podcastUuid
        episode.title.value = "Playlist title"

        var playlist = Api_SyncUserPlaylist()
        playlist.originalUuid = "playlist"
        playlist.uuid = "playlist"
        playlist.manual.value = true
        playlist.episodes = [episode]
        playlist.episodeOrder = [episodeUuid]

        var record = Api_Record()
        record.playlist = playlist

        var response = Api_SyncUpdateResponse()
        response.records = [record]
        return response
    }
}

private final class FailingURLProtocol: URLProtocol {
    static var requestCount = 0

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        FailingURLProtocol.requestCount += 1
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }

    override func stopLoading() {}
}
