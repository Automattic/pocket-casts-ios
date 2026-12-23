import GRDB
import PocketCastsUtils
import Foundation

class UpNextDataManager {
    static let upNextPlaylistId = 1

    private let columnNames = [
        "id",
        "episodePosition",
        "episodeUuid",
        "playlist_id",
        "title",
        "podcastUuid"
    ]

    private let cache = Mutex((items: [PlaylistEpisode](), uuids: Set<String>()))

    func setup(dbQueue: GRDBQueue) {
        cacheEpisodes(dbQueue: dbQueue)
    }

    // MARK: - Queries

    func allUpNextPlaylistEpisodes(dbQueue: GRDBQueue) -> [PlaylistEpisode] {
        cache.withLock { $0.items }
    }

    func findPlaylistEpisode(uuid: String, dbQueue: GRDBQueue) -> PlaylistEpisode? {
        cache.withLock { cache in
            for episode in cache.items {
                if episode.episodeUuid == uuid {
                    return episode
                }
            }

            return nil
        }
    }

    func playlistEpisodeAt(index: Int, dbQueue: GRDBQueue) -> PlaylistEpisode? {
        cache.withLock { $0.items[safe: index] }
    }

    func positionForPlaylistEpisode(bottomOfList: Bool, dbQueue: GRDBQueue) -> Int32 {
        cache.withLock { cache in
            if bottomOfList {
                if let lastItem = cache.items.last {
                    return lastItem.episodePosition + 1
                }
            }

            return 1
        }
    }

    func playlistEpisodeCount(dbQueue: GRDBQueue) -> Int {
        cache.withLock { $0.items.count }
    }

    func isEpisodePresent(uuid: String, dbQueue: GRDBQueue) -> Bool {
        cache.withLock { $0.uuids.contains(uuid) }
    }

    // MARK: - Updates

    func save(playlistEpisode: PlaylistEpisode, dbQueue: GRDBQueue) {
        save(playlistEpisodes: [playlistEpisode], dbQueue: dbQueue)
    }

    func save(playlistEpisodes: [PlaylistEpisode], dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            try write(playlistEpisodes, in: db)
        }
    }

    /// Adds the episodes to the top or bottom of the queue, moving the ones that are already in it.
    func add(playlistEpisodes: [PlaylistEpisode], toTop: Bool, dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            let queue = try fetchEpisodes(in: db)
            let queued = episodesByUuid(queue)
            try write(playlistEpisodes.map { queued[$0.episodeUuid] ?? $0 }, toTop: toTop, of: queue, in: db)
        }
    }

    /// Moves the episodes to the top or bottom of the queue, skipping the ones that are no longer in it.
    func movePlaylistEpisodes(uuids: [String], toTop: Bool, dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            let queue = try fetchEpisodes(in: db)
            let queued = episodesByUuid(queue)
            try write(uuids.compactMap { queued[$0] }, toTop: toTop, of: queue, in: db)
        }
    }

    func movePlaylistEpisode(from: Int, to: Int, dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            try moveEpisode(at: from, to: to, of: fetchEpisodes(in: db), in: db)
        }
    }

    func movePlaylistEpisode(uuid: String, to: Int, dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            let queue = try fetchEpisodes(in: db)
            guard let index = queue.firstIndex(where: { $0.episodeUuid == uuid }) else { return }

            try moveEpisode(at: index, to: to, of: queue, in: db)
        }
    }

    /// Reorders the queue to match `uuids`. The first episode stays at the top, and the ones missing from `uuids` go to the bottom.
    func reorderPlaylistEpisodes(uuids: [String], dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            let queue = try fetchEpisodes(in: db)
            var remaining = Array(queue.dropFirst())
            var ordered = Array(queue.prefix(1))
            for uuid in uuids {
                if let index = remaining.firstIndex(where: { $0.episodeUuid == uuid }) {
                    ordered.append(remaining.remove(at: index))
                }
            }
            try saveOrdering(of: ordered + remaining, in: db)
        }
    }

    func delete(playlistEpisode: PlaylistEpisode, dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE id = ? AND playlist_id = ?", values: [playlistEpisode.id, UpNextDataManager.upNextPlaylistId])
        }
    }

    func deleteAllUpNextEpisodes(dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue, savesOrdering: false) { db in
            try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_id = ?", values: [UpNextDataManager.upNextPlaylistId])
        }
    }

    func deleteAllUpNextEpisodesExcept(episodeUuid: String, dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue, savesOrdering: false) { db in
            try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE episodeUuid <> ? AND playlist_id = ?", values: [episodeUuid, UpNextDataManager.upNextPlaylistId])
        }
    }

    func deleteAllUpNextEpisodesNotIn(uuids: [String], dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue, savesOrdering: false) { db in
            if uuids.isEmpty {
                try db.executeUpdate(
                    "DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_id = ?",
                    values: [UpNextDataManager.upNextPlaylistId]
                )
            } else {
                try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE episodeUuid NOT IN (\(DataHelper.convertArrayToInString(uuids))) AND playlist_id = ?", values: [UpNextDataManager.upNextPlaylistId])
            }
        }
    }

    func deleteAllUpNextEpisodesIn(uuids: [String], dbQueue: GRDBQueue) {
        guard !uuids.isEmpty else { return }
        update(dbQueue: dbQueue) { db in
            try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE episodeUuid IN (\(DataHelper.convertArrayToInString(uuids))) AND playlist_id = ?", values: [UpNextDataManager.upNextPlaylistId])
        }
    }

    // MARK: - Transactions

    /// Runs `changes` in a single transaction, and updates the cache before any other write can start.
    private func update(dbQueue: GRDBQueue, savesOrdering: Bool = true, function: String = #function, _ changes: (PCDatabase) throws -> Void) {
        do {
            try dbQueue.dbPool.writeWithoutTransaction { database in
                var episodes = [PlaylistEpisode]()
                try database.inTransaction {
                    let db = GRDBDatabase(database: database)
                    try changes(db)
                    episodes = try fetchEpisodes(in: db)
                    if savesOrdering {
                        try saveOrdering(of: episodes, in: db)
                    }
                    return .commit
                }
                updateCache(episodes)
            }
        } catch {
            FileLog.shared.addMessage("UpNextDataManager.\(function) error: \(error)")
            dbQueue.logger?.log(error: error, context: [:])
        }
    }

    private func write(_ playlistEpisodes: [PlaylistEpisode], toTop: Bool, of queue: [PlaylistEpisode], in db: PCDatabase) throws {
        let firstPosition = toTop ? 1 : (queue.last?.episodePosition ?? 0) + 1
        for (index, playlistEpisode) in playlistEpisodes.enumerated() {
            playlistEpisode.episodePosition = firstPosition + Int32(index)
        }
        try write(playlistEpisodes, in: db)
    }

    private func write(_ playlistEpisodes: [PlaylistEpisode], in db: PCDatabase) throws {
        guard let topPosition = playlistEpisodes.first?.episodePosition else { return }

        // move every episode after this one down, if there are any
        try db.executeUpdate(
            """
            UPDATE \(DataManager.playlistEpisodeTableName)
            SET episodePosition = episodePosition + ?
            WHERE episodePosition >= ?
              AND wasDeleted = 0
              AND playlist_id = ?
              AND episodeUuid NOT IN (\(DataHelper.convertArrayToInString(playlistEpisodes.map(\.episodeUuid))))
            """,
            values: [playlistEpisodes.count, topPosition, UpNextDataManager.upNextPlaylistId]
        )

        for playlistEpisode in playlistEpisodes {
            if playlistEpisode.id == 0 {
                playlistEpisode.id = DBUtils.generateUniqueId()
                try db.executeUpdate("INSERT INTO \(DataManager.playlistEpisodeTableName) (\(columnNames.joined(separator: ","))) VALUES \(DBUtils.valuesQuestionMarks(amount: columnNames.count))", values: createValuesFrom(playlistEpisode: playlistEpisode))
            } else {
                let setStatement = "\(columnNames.joined(separator: " = ?, ")) = ?"
                try db.executeUpdate("UPDATE \(DataManager.playlistEpisodeTableName) SET \(setStatement) WHERE id = ?", values: createValuesFrom(playlistEpisode: playlistEpisode, includeIdForWhere: true))
            }
        }
    }

    private func moveEpisode(at index: Int, to: Int, of queue: [PlaylistEpisode], in db: PCDatabase) throws {
        guard queue.indices.contains(index) else { return }

        var queue = queue
        let episode = queue.remove(at: index)
        queue.insert(episode, at: min(to, queue.count))
        try saveOrdering(of: queue, in: db)
    }

    private func saveOrdering(of queue: [PlaylistEpisode], in db: PCDatabase) throws {
        let changedOnly = FeatureFlag.efficientUpNextSaves.enabled
        for (index, episode) in queue.enumerated() where !changedOnly || episode.episodePosition != Int32(index) {
            try db.executeUpdate("UPDATE \(DataManager.playlistEpisodeTableName) SET episodePosition = ? WHERE id = ?", values: [index, episode.id])
            episode.episodePosition = Int32(index)
        }
    }

    private func fetchEpisodes(in db: PCDatabase) throws -> [PlaylistEpisode] {
        let resultSet = try db.executeQuery("SELECT * from \(DataManager.playlistEpisodeTableName) WHERE playlist_id = ? ORDER by episodePosition", values: [UpNextDataManager.upNextPlaylistId])
        var episodes = [PlaylistEpisode]()
        while resultSet.next() {
            episodes.append(createEpisodeFrom(resultSet: resultSet))
        }
        return episodes
    }

    private func episodesByUuid(_ queue: [PlaylistEpisode]) -> [String: PlaylistEpisode] {
        Dictionary(queue.map { ($0.episodeUuid, $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: - Caching

    private func cacheEpisodes(dbQueue: GRDBQueue) {
        dbQueue.read { db in
            do {
                updateCache(try fetchEpisodes(in: db))
            } catch {
                FileLog.shared.addMessage("UpNextDataManager.cacheEpisodes error: \(error)")
            }
        }
    }

    private func updateCache(_ episodes: [PlaylistEpisode]) {
        cache.withLock { $0 = (episodes, Set(episodes.map(\.episodeUuid))) }
    }

    // MARK: - Conversion

    private func createEpisodeFrom(resultSet rs: PCDBResultSet) -> PlaylistEpisode {
        let episode = PlaylistEpisode()

        episode.id = rs.longLongInt(forColumn: "id")
        episode.episodePosition = rs.int(forColumn: "episodePosition")
        episode.episodeUuid = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "episodeUuid")
        episode.title = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "title")
        episode.podcastUuid = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "podcastUuid")

        return episode
    }

    private func createValuesFrom(playlistEpisode: PlaylistEpisode, includeIdForWhere: Bool = false) -> [Any] {
        var values = [Any]()
        values.append(playlistEpisode.id)
        values.append(playlistEpisode.episodePosition)
        values.append(playlistEpisode.episodeUuid)
        values.append(UpNextDataManager.upNextPlaylistId)
        values.append(playlistEpisode.title)
        values.append(playlistEpisode.podcastUuid)

        if includeIdForWhere {
            values.append(playlistEpisode.id)
        }

        return values
    }
}
