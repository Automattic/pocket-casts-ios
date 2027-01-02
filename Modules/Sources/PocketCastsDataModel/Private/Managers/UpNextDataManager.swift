import PocketCastsUtils
import Foundation
import GRDB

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

    private let cache = Mutex((items: [UpNextEpisode](), uuids: Set<String>()))

    func setup(dbQueue: GRDBQueue) {
        cacheEpisodes(dbQueue: dbQueue)
    }

    // MARK: - Queries

    func allUpNextPlaylistEpisodes(dbQueue: GRDBQueue) -> [UpNextEpisode] {
        cache.withLock { $0.items }
    }

    func findUpNextEpisode(uuid: String, dbQueue: GRDBQueue) -> UpNextEpisode? {
        let items = cache.withLock { $0.items }
        return items.first { $0.episodeUuid == uuid }
    }

    func upNextEpisodeAt(index: Int, dbQueue: GRDBQueue) -> UpNextEpisode? {
        cache.withLock { $0.items[safe: index] }
    }

    func positionForUpNextEpisode(bottomOfList: Bool, dbQueue: GRDBQueue) -> Int32 {
        cache.withLock { cache in
            if bottomOfList {
                if let lastItem = cache.items.last {
                    return lastItem.episodePosition + 1
                }
            }

            return 1
        }
    }

    func upNextEpisodeCount(dbQueue: GRDBQueue) -> Int {
        cache.withLock { $0.items.count }
    }

    func isEpisodePresent(uuid: String, dbQueue: GRDBQueue) -> Bool {
        cache.withLock { $0.uuids.contains(uuid) }
    }

    // MARK: - Updates

    func save(upNextEpisode: UpNextEpisode, dbQueue: GRDBQueue) {
        save(upNextEpisodes: [upNextEpisode], dbQueue: dbQueue)
    }

    func save(upNextEpisodes: [UpNextEpisode], dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            try save(upNextEpisodes, in: db)
        }
    }

    private func save(_ upNextEpisodes: [UpNextEpisode], in db: PCDatabase) throws {
        guard !upNextEpisodes.isEmpty else { return }
        let topPosition = upNextEpisodes[0].episodePosition
        let uuids = upNextEpisodes.map(\.episodeUuid)
        // move every episode after this one down , if there are any
        try db.executeUpdate(
            """
            UPDATE \(DataManager.playlistEpisodeTableName)
            SET episodePosition = episodePosition + ?
            WHERE episodePosition >= ?
              AND wasDeleted = 0
              AND playlist_id = ?
              AND episodeUuid NOT IN (\(DBUtils.convertArrayToInString(uuids)))
            """,
            values: [upNextEpisodes.count, topPosition, UpNextDataManager.upNextPlaylistId]
        )

        for var upNextEpisode in upNextEpisodes {
            if upNextEpisode.id == 0 {
                upNextEpisode.id = DBUtils.generateUniqueId()
                try db.executeUpdate("INSERT INTO \(DataManager.playlistEpisodeTableName) (\(self.columnNames.joined(separator: ","))) VALUES \(DBUtils.valuesQuestionMarks(amount: self.columnNames.count))", values: self.createValuesFrom(upNextEpisode: upNextEpisode))
            } else {
                let setStatement = "\(self.columnNames.joined(separator: " = ?, ")) = ?"
                try db.executeUpdate("UPDATE \(DataManager.playlistEpisodeTableName) SET \(setStatement) WHERE id = ?", values: self.createValuesFrom(upNextEpisode: upNextEpisode, includeIdForWhere: true))
            }
        }
    }

    func delete(upNextEpisode: UpNextEpisode, dbQueue: GRDBQueue) {
        deleteEpisodes(where: "id = ?", values: [upNextEpisode.id], dbQueue: dbQueue)
    }

    func deleteAllUpNextEpisodes(dbQueue: GRDBQueue) {
        deleteEpisodes(where: "1", dbQueue: dbQueue)
    }

    func deleteAllUpNextEpisodesExcept(episodeUuid: String, dbQueue: GRDBQueue) {
        deleteEpisodes(where: "episodeUuid <> ?", values: [episodeUuid], dbQueue: dbQueue)
    }

    func deleteAllUpNextEpisodesNotIn(uuids: [String], dbQueue: GRDBQueue) {
        guard !uuids.isEmpty else {
            deleteAllUpNextEpisodes(dbQueue: dbQueue)
            return
        }
        deleteEpisodes(where: "episodeUuid NOT IN (\(DBUtils.convertArrayToInString(uuids)))", dbQueue: dbQueue)
    }

    func deleteAllUpNextEpisodesIn(uuids: [String], changes: UpNextChangesDataManager?, dbQueue: GRDBQueue) -> Bool {
        guard !uuids.isEmpty else { return false }

        var removed = false
        let committed = dbQueue.write { (db: Database) in
            let database = GRDBDatabase(database: db)
            // Record only the rows this transaction removed, even if sync just changed the queue.
            for batch in uuids.chunked(into: db.maximumStatementArgumentCount) {
                let sql = """
                DELETE FROM \(DataManager.playlistEpisodeTableName)
                WHERE playlist_id = \(Self.upNextPlaylistId) AND episodeUuid IN \(DBUtils.valuesQuestionMarks(amount: batch.count))
                RETURNING episodeUuid
                """
                for uuid in try String.fetchAll(db, sql: sql, arguments: StatementArguments(batch)) {
                    try changes?.saveUpdate(action: .remove, episodeUuid: uuid, in: database)
                    removed = true
                }
            }
            guard removed else { return }

            // A failed ordering read must roll back the deletion and its sync records.
            let sql = "SELECT id, episodePosition FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_id = ? ORDER BY episodePosition"
            let rows = try Row.fetchAll(db, sql: sql, arguments: [Self.upNextPlaylistId])
            let changedOnly = FeatureFlag.efficientUpNextSaves.enabled
            for (index, row) in rows.enumerated() where !changedOnly || row["episodePosition"] != index {
                let id: Int64 = row["id"]
                try db.execute(sql: "UPDATE \(DataManager.playlistEpisodeTableName) SET episodePosition = ? WHERE id = ?", arguments: [index, id])
            }
        }
        guard committed, removed else { return false }
        cacheEpisodes(dbQueue: dbQueue)
        return true
    }

    private func deleteEpisodes(where condition: String, values: [Any] = [], dbQueue: GRDBQueue, function: String = #function) {
        update(dbQueue: dbQueue, function: function) { db in
            try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE \(condition) AND playlist_id = ?", values: values + [UpNextDataManager.upNextPlaylistId])
        }
    }

    func moveUpNextEpisode(from: Int, to: Int, dbQueue: GRDBQueue) {
        var queue = cache.withLock { $0.items }
        if queue.indices.contains(from) {
            let episodeToMove = queue.remove(at: from)
            queue.insert(episodeToMove, at: min(to, queue.count))
        }
        update(dbQueue: dbQueue) { db in
            try saveOrdering(of: queue, in: db)
        }
    }

    /// Runs `change`, then renumbers the queue to leave no gaps in the positions.
    private func update(dbQueue: GRDBQueue, function: String = #function, _ change: (PCDatabase) throws -> Void) {
        dbQueue.write(function: function, change)
        cacheEpisodes(dbQueue: dbQueue)

        let queue = cache.withLock { $0.items }
        guard queue.enumerated().contains(where: { $1.episodePosition != Int32($0) }) else { return }
        dbQueue.write(function: function) { db in
            try saveOrdering(of: queue, in: db)
        }
        cacheEpisodes(dbQueue: dbQueue)
    }

    // MARK: - Caching

    private func cacheEpisodes(dbQueue: GRDBQueue) {
        dbQueue.read { db in
            do {
                let newItems = try fetchEpisodes(in: db)
                let newUuids = Set(newItems.map(\.episodeUuid))
                cache.withLock { $0 = (newItems, newUuids) }
            } catch {
                FileLog.shared.addMessage("UpNextDataManager.cacheEpisodes error: \(error)")
            }
        }
    }

    private func fetchEpisodes(in db: PCDatabase) throws -> [UpNextEpisode] {
        let resultSet = try db.executeQuery("SELECT * from \(DataManager.playlistEpisodeTableName) WHERE playlist_id = ? ORDER by episodePosition", values: [UpNextDataManager.upNextPlaylistId])

        var episodes = [UpNextEpisode]()
        while resultSet.next() {
            episodes.append(createEpisodeFrom(resultSet: resultSet))
        }
        return episodes
    }

    // MARK: - Ordering

    private func saveOrdering(of queue: [UpNextEpisode], in db: PCDatabase) throws {
        let changedOnly = FeatureFlag.efficientUpNextSaves.enabled
        for (index, episode) in queue.enumerated() where !changedOnly || episode.episodePosition != Int32(index) {
            try db.executeUpdate("UPDATE \(DataManager.playlistEpisodeTableName) SET episodePosition = ? WHERE id = ?", values: [index, episode.id])
        }
    }

    // MARK: - Conversion

    private func createEpisodeFrom(resultSet rs: PCDBResultSet) -> UpNextEpisode {
        var episode = UpNextEpisode()

        episode.id = rs.longLongInt(forColumn: "id")
        episode.episodePosition = rs.int(forColumn: "episodePosition")
        episode.episodeUuid = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "episodeUuid")
        episode.title = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "title")
        episode.podcastUuid = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "podcastUuid")

        return episode
    }

    private func createValuesFrom(upNextEpisode: UpNextEpisode, includeIdForWhere: Bool = false) -> [Any] {
        var values = [Any]()
        values.append(upNextEpisode.id)
        values.append(upNextEpisode.episodePosition)
        values.append(upNextEpisode.episodeUuid)
        values.append(UpNextDataManager.upNextPlaylistId)
        values.append(upNextEpisode.title)
        values.append(upNextEpisode.podcastUuid)

        if includeIdForWhere {
            values.append(upNextEpisode.id)
        }

        return values
    }
}
