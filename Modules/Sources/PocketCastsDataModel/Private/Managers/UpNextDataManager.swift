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

    private let cache = Mutex((items: [UpNextEpisode](), uuids: Set<String>()))

    func setup(dbQueue: GRDBQueue) {
        dbQueue.read { db in
            try cacheEpisodes(in: db)
        }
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

    /// Adds the episodes to the top or bottom of the queue, moving the ones that are already in it.
    func add(upNextEpisodes: [UpNextEpisode], toTop: Bool, dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            let queue = try fetchEpisodes(in: db)
            let episodes = upNextEpisodes.map { new in queue.first { $0.episodeUuid == new.episodeUuid } ?? new }
            try save(episodes, toTop: toTop, of: queue, in: db)
        }
    }

    /// Moves the episodes to the top or bottom of the queue, skipping the ones that are no longer in it.
    func moveUpNextEpisodes(uuids: [String], toTop: Bool, dbQueue: GRDBQueue) {
        update(dbQueue: dbQueue) { db in
            let queue = try fetchEpisodes(in: db)
            let episodes = uuids.compactMap { uuid in queue.first { $0.episodeUuid == uuid } }
            try save(episodes, toTop: toTop, of: queue, in: db)
        }
    }

    private func save(_ upNextEpisodes: [UpNextEpisode], toTop: Bool, of queue: [UpNextEpisode], in db: PCDatabase) throws {
        let firstPosition = toTop ? 1 : (queue.last?.episodePosition ?? 0) + 1
        var upNextEpisodes = upNextEpisodes
        for index in upNextEpisodes.indices {
            upNextEpisodes[index].episodePosition = firstPosition + Int32(index)
        }
        try save(upNextEpisodes, in: db)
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

    func deleteAllUpNextEpisodesIn(uuids: [String], dbQueue: GRDBQueue) {
        guard !uuids.isEmpty else { return }
        deleteEpisodes(where: "episodeUuid IN (\(DBUtils.convertArrayToInString(uuids)))", dbQueue: dbQueue)
    }

    private func deleteEpisodes(where condition: String, values: [Any] = [], dbQueue: GRDBQueue, function: String = #function) {
        update(dbQueue: dbQueue, function: function) { db in
            try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE \(condition) AND playlist_id = ?", values: values + [UpNextDataManager.upNextPlaylistId])
        }
    }

    func moveUpNextEpisode(from: Int, to: Int, dbQueue: GRDBQueue) {
        moveUpNextEpisode(to: to, dbQueue: dbQueue) { $0.indices.contains(from) ? from : nil }
    }

    func moveUpNextEpisode(uuid: String, to: Int, dbQueue: GRDBQueue) {
        moveUpNextEpisode(to: to, dbQueue: dbQueue) { $0.firstIndex { $0.episodeUuid == uuid } }
    }

    private func moveUpNextEpisode(to: Int, dbQueue: GRDBQueue, from index: ([UpNextEpisode]) -> Int?) {
        update(dbQueue: dbQueue) { db in
            var queue = try fetchEpisodes(in: db)
            guard let from = index(queue) else { return }

            let episodeToMove = queue.remove(at: from)
            queue.insert(episodeToMove, at: min(to, queue.count))
            try saveOrdering(of: queue, in: db)
        }
    }

    /// Reorders the queue to match `uuids`. The first episode stays at the top, and the ones missing from `uuids` go to the bottom.
    func reorderUpNextEpisodes(uuids: [String], dbQueue: GRDBQueue) {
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

    /// Runs `change`, renumbers the queue to leave no gaps in the positions, and refreshes the cache in a single transaction.
    private func update(dbQueue: GRDBQueue, function: String = #function, _ change: (PCDatabase) throws -> Void) {
        dbQueue.write(function: function) { db in
            try change(db)
            try saveOrdering(of: fetchEpisodes(in: db), in: db)
            try cacheEpisodes(in: db)
        }
    }

    // MARK: - Caching

    private func cacheEpisodes(in db: PCDatabase) throws {
        let newItems = try fetchEpisodes(in: db)
        let newUuids = Set(newItems.map(\.episodeUuid))
        cache.withLock { $0 = (newItems, newUuids) }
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
