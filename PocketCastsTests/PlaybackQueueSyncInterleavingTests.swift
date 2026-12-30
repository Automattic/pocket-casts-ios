import GRDB
import XCTest
@testable import podcasts
@testable import PocketCastsDataModel

/// Edits the queue while an Up Next sync commits its changes between the start of the edit and its write.
final class PlaybackQueueSyncInterleavingTests: XCTestCase {
    private var databaseFolder: URL!
    private var dataManager: InterleavingDataManager!
    private var playbackQueue: PlaybackQueue!

    override func setUpWithError() throws {
        databaseFolder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: databaseFolder, withIntermediateDirectories: true)
        let dbPool = try DatabasePool(path: databaseFolder.appendingPathComponent("db.sqlite3").path)
        dataManager = InterleavingDataManager(dbQueue: GRDBQueue(dbPool: dbPool))
        playbackQueue = PlaybackQueue(dataManager: dataManager)
        applySync(["now-playing", "a", "b", "c"])
    }

    override func tearDownWithError() throws {
        try dataManager.dbQueue.dbPool.close()
        try FileManager.default.removeItem(at: databaseFolder)
    }

    func testAddKeepsAQueuedEpisodeThatTheSyncRemoves() {
        dataManager.onEdit = { self.applySync(["now-playing", "a", "c"]) }

        playbackQueue.add(episode: episode("b"), fireNotification: false, toTop: true)

        assertQueue(["now-playing", "b", "a", "c"])
    }

    func testAddDoesNotDuplicateAnEpisodeThatTheSyncAdds() {
        dataManager.onEdit = { self.applySync(["now-playing", "d", "a", "b", "c"]) }

        playbackQueue.add(episode: episode("d"), fireNotification: false)

        assertQueue(["now-playing", "a", "b", "c", "d"])
    }

    func testBulkAddUsesTheQueueThatTheSyncSaved() {
        dataManager.onEdit = { self.applySync(["now-playing", "a", "c", "d"]) }

        playbackQueue.bulkAdd([episode("b"), episode("d")], toTop: true)

        assertQueue(["now-playing", "b", "d", "a", "c"])
    }

    func testBulkMoveToBottomGoesBelowEpisodesThatTheSyncAdds() {
        let selected = dataManager.allUpNextPlaylistEpisodes().filter { $0.episodeUuid == "a" }
        dataManager.onEdit = { self.applySync(["now-playing", "a", "b", "c", "d", "e"]) }

        playbackQueue.bulkMove(selected, toTop: false)

        assertQueue(["now-playing", "b", "c", "d", "e", "a"])
    }

    func testBulkMoveDoesNotBringBackAnEpisodeThatTheSyncRemoves() {
        let selected = dataManager.allUpNextPlaylistEpisodes().filter { ["a", "b"].contains($0.episodeUuid) }
        dataManager.onEdit = { self.applySync(["now-playing", "b", "c"]) }

        playbackQueue.bulkMove(selected, toTop: false)

        assertQueue(["now-playing", "c", "b"])
    }

    func testMoveMovesTheRequestedEpisodeWhenTheSyncShiftsPositions() {
        dataManager.onEdit = { self.applySync(["now-playing", "d", "a", "b", "c"]) }

        playbackQueue.move(episode: episode("b"), to: 0)

        assertQueue(["now-playing", "b", "d", "a", "c"])
    }

    func testReorderKeepsTheNowPlayingEpisodeThatTheSyncSaved() {
        dataManager.onEdit = { self.applySync(["a", "now-playing", "b", "c"]) }

        playbackQueue.reorderUpNext(sortedEpisodes: [episode("c"), episode("b"), episode("a")])

        assertQueue(["a", "c", "b", "now-playing"])
    }

    private func assertQueue(_ uuids: [String], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNil(dataManager.onEdit, "The sync didn't run during the edit", file: file, line: line)
        let queue = dataManager.allUpNextPlaylistEpisodes()
        XCTAssertEqual(queue.map(\.episodeUuid), uuids, file: file, line: line)
        XCTAssertEqual(queue.map { Int($0.episodePosition) }, Array(uuids.indices), file: file, line: line)
    }

    /// Saves the queue the way `UpNextSyncTask` applies a server response.
    private func applySync(_ uuids: [String]) {
        let queued = Dictionary(uniqueKeysWithValues: dataManager.allUpNextPlaylistEpisodes().map { ($0.episodeUuid, $0) })
        dataManager.save(upNextEpisodes: uuids.enumerated().map { index, uuid in
            var item = UpNextEpisode()
            item.id = queued[uuid]?.id ?? 0
            item.episodeUuid = uuid
            item.title = uuid
            item.episodePosition = Int32(index)
            return item
        })
        dataManager.deleteAllUpNextEpisodesNotIn(uuids: uuids)
    }

    private func episode(_ uuid: String) -> Episode {
        let episode = Episode()
        episode.uuid = uuid
        episode.title = uuid
        return episode
    }
}

/// Runs `onEdit` once, right before the edit starts its transaction.
private final class InterleavingDataManager: DataManager {
    var onEdit: (() -> Void)?

    private func interleave() {
        let onEdit = onEdit
        self.onEdit = nil
        onEdit?()
    }

    override func add(upNextEpisodes: [UpNextEpisode], toTop: Bool) {
        interleave()
        super.add(upNextEpisodes: upNextEpisodes, toTop: toTop)
    }

    override func moveUpNextEpisodes(uuids: [String], toTop: Bool) {
        interleave()
        super.moveUpNextEpisodes(uuids: uuids, toTop: toTop)
    }

    override func moveUpNextEpisode(uuid: String, to: Int) {
        interleave()
        super.moveUpNextEpisode(uuid: uuid, to: to)
    }

    override func reorderUpNextEpisodes(uuids: [String]) {
        interleave()
        super.reorderUpNextEpisodes(uuids: uuids)
    }
}
