import PocketCastsUtils
import Foundation
import GRDB

class PlaylistDataManager {
    func count(includeDeleted: Bool, dbQueue: GRDBQueue) -> Int {
        var count = 0
        dbQueue.read { db in
            do {
                let query = includeDeleted ? "SELECT COUNT(*) from \(DataManager.playlistsTableName)" : "SELECT COUNT(*) from \(DataManager.playlistsTableName) WHERE wasDeleted = 0"
                let resultSet = try db.executeQuery(query, values: nil)

                if resultSet.next() {
                    count = resultSet.long(forColumnIndex: 0)
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.count error: \(error)")
            }
        }
        return count
    }

    func playlistEpisodeCount(clause: PlaylistQueryBuilder.SelectClause, playlist: EpisodeFilter, episodeUuidToAdd: String?, shouldShowArchived: Bool, dbQueue: GRDBQueue) -> Int {
        var count = 0
        dbQueue.read { db in
            do {
                let query = PlaylistQueryBuilder.query(clause: clause, for: playlist, episodeUuidToAdd: episodeUuidToAdd, shouldShowArchived: shouldShowArchived)
                let resultSet = try db.executeQuery(query, values: nil)

                if resultSet.next() {
                    count = resultSet.long(forColumnIndex: 0)
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.smartPlaylistEpisodeCount error: \(error)")
            }
        }

        return count
    }

    func allPlaylistEpisodeCounts(for playlists: [EpisodeFilter], episodeUuidsToAdd: [String: String], dbQueue: GRDBQueue) -> [String: Int] {
        let queries = playlists.map { playlist in
            let episodeUuidToAdd = episodeUuidsToAdd[playlist.uuid]
            return (
                uuid: playlist.uuid,
                count: PlaylistQueryBuilder.query(clause: .allEpisodeCount, for: playlist, episodeUuidToAdd: episodeUuidToAdd),
                condition: playlist.manual ? nil : PlaylistQueryBuilder.smartPlaylistCondition(for: playlist, episodeUuidToAdd: episodeUuidToAdd)
            )
        }
        var counts: [String: Int] = [:]
        dbQueue.read { db in
            do {
                var scans: [(uuid: String, count: String, condition: String)] = []
                for query in queries {
                    if let condition = query.condition, try readsEveryEpisode(condition: condition, db: db) {
                        scans.append((query.uuid, query.count, condition))
                    } else {
                        counts[query.uuid] = try count(query: query.count, db: db)
                    }
                }
                if scans.count > 1, try !hasEpisodesSavedTwice(db: db) {
                    let resultSet = try db.executeQuery(PlaylistQueryBuilder.episodeCountsQuery(conditions: scans.map(\.condition)), values: nil)
                    if resultSet.next() {
                        for (index, scan) in scans.enumerated() {
                            counts[scan.uuid] = resultSet.long(forColumnIndex: Int32(index))
                        }
                    }
                } else {
                    for scan in scans {
                        counts[scan.uuid] = try count(query: scan.count, db: db)
                    }
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.allPlaylistEpisodeCounts error: \(error)")
            }
        }
        return counts
    }

    func playlistsCountedTogether(_ playlists: [EpisodeFilter], dbQueue: GRDBQueue) -> [EpisodeFilter] {
        let smartPlaylists = playlists.filter { !$0.manual }
        let conditions = smartPlaylists.map { PlaylistQueryBuilder.smartPlaylistCondition(for: $0) }
        var together: [EpisodeFilter] = []
        dbQueue.read { db in
            do {
                for (playlist, condition) in zip(smartPlaylists, conditions) where try readsEveryEpisode(condition: condition, db: db) {
                    together.append(playlist)
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.playlistsCountedTogether error: \(error)")
            }
        }
        return together.count > 1 ? together : []
    }

    private func count(query: String, db: any PCDatabase) throws -> Int {
        let resultSet = try db.executeQuery(query, values: nil)
        return resultSet.next() ? resultSet.long(forColumnIndex: 0) : 0
    }

    private func readsEveryEpisode(condition: String, db: any PCDatabase) throws -> Bool {
        let query = "EXPLAIN QUERY PLAN SELECT COUNT(*) FROM \(DataManager.episodeTableName) episode WHERE episode.archived = 0 AND \(condition)"
        let resultSet = try db.executeQuery(query, values: nil)
        while resultSet.next() {
            if resultSet.string(forColumn: "detail") == "SCAN episode" {
                return true
            }
        }
        return false
    }

    private func hasEpisodesSavedTwice(db: any PCDatabase) throws -> Bool {
        try db.executeQuery("SELECT 1 FROM \(DataManager.episodeTableName) GROUP BY uuid HAVING COUNT(*) > 1 LIMIT 1", values: nil).next()
    }

    func playlistContainsPodcast(podcastUuid: String, includeDeleted: Bool = false, dbQueue: GRDBQueue) -> Bool {
        var exists = false
        dbQueue.read { db in
            do {
                let query = PlaylistQueryBuilder.podcastExistsInPlaylistEpisodesQuery(includeDeleted: includeDeleted)
                let resultSet = try db.executeQuery(query, values: [podcastUuid])

                exists = resultSet.next()
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.playlistContainsPodcast error: \(error)")
            }
        }

        return exists
    }

    func allPlaylists(includeDeleted: Bool, dbQueue: GRDBQueue) -> [EpisodeFilter] {
        let query = includeDeleted ? "SELECT * from \(DataManager.playlistsTableName) ORDER BY sortPosition ASC" : "SELECT * from \(DataManager.playlistsTableName) WHERE wasDeleted = 0 ORDER BY sortPosition ASC"
        return allPlaylists(query: query, values: nil, dbQueue: dbQueue)
    }

    func allSmartPlaylists(includeDeleted: Bool, dbQueue: GRDBQueue) -> [EpisodeFilter] {
        let query = includeDeleted ? "SELECT * from \(DataManager.playlistsTableName) WHERE manual = 0 ORDER BY sortPosition ASC" : "SELECT * from \(DataManager.playlistsTableName) WHERE manual = 0 AND wasDeleted = 0 ORDER BY sortPosition ASC"
        return allPlaylists(query: query, values: nil, dbQueue: dbQueue)
    }

    func allManualPlaylists(includeDeleted: Bool, dbQueue: GRDBQueue) -> [EpisodeFilter] {
        let query = includeDeleted ? "SELECT * from \(DataManager.playlistsTableName) WHERE manual = 1 ORDER BY sortPosition ASC" : "SELECT * from \(DataManager.playlistsTableName) WHERE manual = 1 AND wasDeleted = 0 ORDER BY sortPosition ASC"
        return allPlaylists(query: query, values: nil, dbQueue: dbQueue)
    }

    func findBy(uuid: String, dbQueue: GRDBQueue) -> EpisodeFilter? {
        var playlist: EpisodeFilter?
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery("SELECT * from \(DataManager.playlistsTableName) WHERE uuid = ?", values: [uuid])

                if resultSet.next() {
                    playlist = self.createPlaylistFrom(resultSet: resultSet)
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.findBy error: \(error)")
            }
        }

        return playlist
    }

    func deleteDeletedPlaylists(dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("DELETE FROM \(DataManager.playlistsTableName) WHERE wasDeleted = 1", values: nil)
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.deleteDeletedPlaylists error: \(error)")
            }
        }
    }

    func allUnsyncedPlaylists(dbQueue: GRDBQueue) -> [EpisodeFilter] {
        allPlaylists(query: "SELECT * from \(DataManager.playlistsTableName) WHERE syncStatus = ? ORDER BY sortPosition ASC", values: [SyncStatus.notSynced.rawValue], dbQueue: dbQueue)
    }

    func playlistContainsEpisode(episodeUuid: String, includeDeleted: Bool, dbQueue: GRDBQueue) -> Bool {
        var exists = false
        dbQueue.read { db in
            do {
                let query: String
                if includeDeleted {
                    query = "SELECT 1 FROM \(DataManager.playlistEpisodeTableName) WHERE episodeUuid = ? AND playlist_uuid IS NOT NULL LIMIT 1"
                } else {
                    query = "SELECT 1 FROM \(DataManager.playlistEpisodeTableName) WHERE episodeUuid = ? AND wasDeleted = 0 AND playlist_uuid IS NOT NULL LIMIT 1"
                }

                let resultSet = try db.executeQuery(query, values: [episodeUuid])

                exists = resultSet.next()
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.playlistContainsEpisode error: \(error)")
            }
        }

        return exists
    }

    func manualPlaylistUUIDs(for episodeUUID: String, dbQueue: GRDBQueue) -> [String] {
        var uuids: [String] = []
        dbQueue.read { db in
            do {
                let query = """
                        SELECT playlist_uuid
                        FROM \(DataManager.playlistEpisodeTableName)
                        WHERE episodeUuid = ?
                        GROUP BY playlist_uuid
                    """
                let resultSet = try db.executeQuery(query, values: [episodeUUID])

                while resultSet.next() {
                    if let uuid = resultSet.string(forColumn: "playlist_uuid") {
                        uuids.append(uuid)
                    }
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.manualPlaylistUUIDs error: \(error)")
            }
        }
        return uuids
    }

    func updatePosition(playlist: EpisodeFilter, newPosition: Int32, dbQueue: GRDBQueue) {
        playlist.sortPosition = newPosition
        playlist.syncStatus = SyncStatus.notSynced.rawValue
        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.playlistsTableName) SET sortPosition = ?, syncStatus = ?, playlistUpdateDate = ? WHERE uuid = ?", values: [playlist.sortPosition, playlist.syncStatus, Date.now, playlist.uuid])
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.updatePosition error: \(error)")
            }
        }
    }

    /// Reorder a specific episode within a manual playlist to a new index
    func moveEpisode(_ episodeUuid: String, in playlist: EpisodeFilter, to newIndex: Int, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                // Load existing order (id + episodeUuid) for this playlist
                let rs = try db.executeQuery("SELECT id, episodeUuid FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ? ORDER BY episodePosition ASC", values: [playlist.uuid])

                var items = [(id: Int64, uuid: String)]()
                while rs.next() {
                    items.append((id: rs.longLongInt(forColumn: "id"), uuid: DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "episodeUuid")))
                }

                guard let currentIndex = items.firstIndex(where: { $0.uuid == episodeUuid }) else { return }

                let clampedTargetIndex = newIndex.clamped(to: 0...max(items.count - 1, 0))
                if clampedTargetIndex == currentIndex { return }

                var reordered = items
                let element = reordered.remove(at: currentIndex)
                let clampedIndex = newIndex.clamped(to: 0...reordered.count)
                reordered.insert(element, at: clampedIndex)

                // Persist new positions
                for (index, item) in reordered.enumerated() {
                    try db.executeUpdate("UPDATE \(DataManager.playlistEpisodeTableName) SET episodePosition = ? WHERE id = ?", values: [index, item.id])
                }

                playlist.syncStatus = SyncStatus.notSynced.rawValue
                try db.executeUpdate("UPDATE \(DataManager.playlistsTableName) SET syncStatus = ?, playlistUpdateDate = ? WHERE uuid = ?", values: [playlist.syncStatus, Date.now, playlist.uuid])
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.moveEpisode error: \(error)")
            }
        }
    }

    /// Delete specific episodes from a manual playlist and reindex remaining items
    func deleteEpisodes(_ episodeUuids: [String], from playlist: EpisodeFilter, dbQueue: GRDBQueue) {
        guard !episodeUuids.isEmpty else { return }
        dbQueue.write { db in
            let inClause = DataHelper.convertArrayToInString(episodeUuids)
            try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ? AND episodeUuid IN (\(inClause))", values: [playlist.uuid])
            let removedCount = db.changes
            if removedCount == 0 { return }

            // Reindex remaining
            let rs = try db.executeQuery("SELECT id FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ? ORDER BY episodePosition ASC", values: [playlist.uuid])
            var ids = [Int64]()
            while rs.next() { ids.append(rs.longLongInt(forColumn: "id")) }
            for (index, id) in ids.enumerated() {
                try db.executeUpdate("UPDATE \(DataManager.playlistEpisodeTableName) SET episodePosition = ? WHERE id = ?", values: [index, id])
            }

            playlist.syncStatus = SyncStatus.notSynced.rawValue
            try db.executeUpdate("UPDATE \(DataManager.playlistsTableName) SET syncStatus = ?, playlistUpdateDate = ? WHERE uuid = ?", values: [playlist.syncStatus, Date.now, playlist.uuid])
        }
    }

    /// Just delete episodes from a playlist and nothing more
    func rawDeleteEpisodes(_ episodeUuids: [String], from playlist: EpisodeFilter, dbQueue: GRDBQueue) {
        guard !episodeUuids.isEmpty else { return }
        dbQueue.write { db in
            do {
                let inClause = DataHelper.convertArrayToInString(episodeUuids)
                try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ? AND episodeUuid IN (\(inClause))", values: [playlist.uuid])
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.rawDeleteEpisodes error: \(error)")
            }
        }
    }

    /// Delete all playlist-episode relationships for the given playlist
    func deleteAllEpisodes(in playlist: EpisodeFilter, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ? OR playlist_id = ?", values: [playlist.uuid, playlist.id])

                let removedCount = db.changes
                if removedCount > 0 {
                    playlist.syncStatus = SyncStatus.notSynced.rawValue
                    try db.executeUpdate("UPDATE \(DataManager.playlistsTableName) SET syncStatus = ?, playlistUpdateDate = ? WHERE uuid = ?", values: [playlist.syncStatus, Date.now, playlist.uuid])
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.deleteAllEpisodes error: \(error)")
            }
        }
    }

    func save(playlist: EpisodeFilter, dbQueue: GRDBQueue) {
        if playlist.id == 0 {
            playlist.id = DBUtils.generateUniqueId()
        }
        playlist.playlistUpdateDate = .now

        do {
            try dbQueue.dbPool.write { db in
                try playlist.save(db)
            }
        } catch {
            FileLog.shared.addMessage("PlaylistDataManager.save error: \(error)")
        }
    }

    /// Update the playlistUpdateDate for a specific playlist to the given date (defaults to now)
    func updatePlaylistUpdateDate(for playlist: EpisodeFilter, to date: Date, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate(
                    "UPDATE \(DataManager.playlistsTableName) SET playlistUpdateDate = ? WHERE uuid = ?",
                    values: [date, playlist.uuid]
                )
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.updatePlaylistUpdateDate error: \(error)")
            }
        }
    }

    func delete(playlist: EpisodeFilter, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("DELETE FROM \(DataManager.playlistsTableName) WHERE uuid = ?", values: [playlist.uuid])
                try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ? OR playlist_id = ?", values: [playlist.uuid, playlist.id])
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.delete error: \(error)")
            }
        }
    }

    func markAllSynced(dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.playlistsTableName) SET syncStatus = ? WHERE syncStatus = ?", values: [SyncStatus.synced.rawValue, SyncStatus.notSynced.rawValue])
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.markAllSynced error: \(error)")
            }
        }
    }

    func markAllUnsynced(dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("UPDATE \(DataManager.playlistsTableName) SET syncStatus = ? WHERE syncStatus = ?", values: [SyncStatus.notSynced.rawValue, SyncStatus.synced.rawValue])
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.markAllUnsynced error: \(error)")
            }
        }
    }

    private func allPlaylists(query: String, values: [Any]?, dbQueue: GRDBQueue) -> [EpisodeFilter] {
        var allPlaylists = [EpisodeFilter]()
        dbQueue.read { db in
            do {
                let resultSet = try db.executeQuery(query, values: values)

                while resultSet.next() {
                    let filter = self.createPlaylistFrom(resultSet: resultSet)
                    allPlaylists.append(filter)
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.allPlaylists error: \(error)")
            }
        }
        return allPlaylists
    }

    func nextSortPositionForPlaylist(dbQueue: GRDBQueue) -> Int {
        var highestPosition = 0
        dbQueue.read { db in
            do {
                let query = "SELECT MAX(sortPosition) from \(DataManager.playlistsTableName)"
                let resultSet = try db.executeQuery(query, values: nil)

                if resultSet.next() {
                    highestPosition = resultSet.long(forColumnIndex: 0)
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.nextSortPositionForPlaylist error: \(error)")
            }
        }

        return highestPosition + 1
    }

    func firstSortPositionForPlaylist(dbQueue: GRDBQueue) -> Int {
        var lowestPosition = 0
        dbQueue.read { db in
            do {
                let query = "SELECT MIN(sortPosition) from \(DataManager.playlistsTableName)"
                let resultSet = try db.executeQuery(query, values: nil)

                if resultSet.next() {
                    lowestPosition = resultSet.long(forColumnIndex: 0)
                }
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.firstSortPositionForPlaylist error: \(error)")
            }
        }

        return lowestPosition
    }

    func bumpSortPositionForAllPlaylists(adding value: Int, dbQueue: GRDBQueue) {
        dbQueue.write { db in
            do {
                try db.executeUpdate("""
                    UPDATE \(DataManager.playlistsTableName)
                    SET sortPosition = sortPosition + \(value),
                        syncStatus = ?
                    WHERE wasDeleted = 0
                """, values: [SyncStatus.notSynced.rawValue])
            } catch {
                FileLog.shared.addMessage("PlaylistDataManager.bumpSortPositionForAllPlaylists error: \(error)")
            }
        }
    }

    /// Returns a value indicating whether the episodes were added. If `false`, the playlist is full.
    func add(episodes: [Episode], to playlist: EpisodeFilter, dbQueue: GRDBQueue) -> Bool {
        // If the episodes are empty or already larger than our max size, bail
        if episodes.isEmpty || episodes.count > EpisodeDataManager.Constants.Limits.maxPlaylistItems {
            return false
        }

        // Ensure the filter exists and has a valid id before inserting playlist items
        if playlist.id == 0 {
            save(playlist: playlist, dbQueue: dbQueue)
        }

        // Check that the current episode count + new episodes wouldn't overflow, otherwise bail.
        // Callers should generally
        let playlistCount = playlistEpisodeCount(clause: .allEpisodeCount, playlist: playlist, episodeUuidToAdd: nil, shouldShowArchived: true, dbQueue: dbQueue)
        let isFull = playlistCount + episodes.count > EpisodeDataManager.Constants.Limits.maxPlaylistItems

        if isFull { return false }

        dbQueue.write { db in
            do {
                // Find current max position for this playlist (by playlist_uuid)
                var startPosition: Int32 = 0
                do {
                    let rs = try db.executeQuery("SELECT COALESCE(MAX(episodePosition), 0) FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ?", values: [playlist.uuid])
                    if rs.next() {
                        startPosition = rs.int(forColumnIndex: 0)
                    }
                }

                var nextPosition = startPosition

                // Insert each episode, avoiding duplicates for this playlist
                for episode in episodes {
                    // Ensure uniqueness within this playlist
                    try db.executeUpdate("DELETE FROM \(DataManager.playlistEpisodeTableName) WHERE playlist_uuid = ? AND episodeUuid = ?", values: [playlist.uuid, episode.uuid])

                    nextPosition += 1
                    let insertColumns = [
                        "id",
                        "episodePosition",
                        "episodeUuid",
                        "playlist_id",
                        "title",
                        "podcastUuid",
                        "playlist_uuid"
                    ].joined(separator: ",")

                    let values: [Any] = [
                        DBUtils.generateUniqueId(),
                        nextPosition,
                        episode.uuid,
                        playlist.id,
                        episode.displayableTitle(),
                        episode.podcastUuid,
                        playlist.uuid
                    ]

                    try db.executeUpdate("INSERT INTO \(DataManager.playlistEpisodeTableName) (\(insertColumns)) VALUES (?,?,?,?,?,?,?)", values: values)
                }
            } catch {
                FileLog.shared.addMessage("EpisodeFilterDataManager.addEpisodes error: \(error)")
            }
        }

        return true
    }

    // MARK: - Conversion

    private func createPlaylistFrom(resultSet rs: PCDBResultSet) -> EpisodeFilter {
        let playlist = EpisodeFilter()
        playlist.id = rs.longLongInt(forColumn: "id")
        playlist.autoDownloadEpisodes = rs.bool(forColumn: "autoDownloadEpisodes")
        playlist.customIcon = rs.int(forColumn: "customIcon")
        playlist.filterAllPodcasts = rs.bool(forColumn: "filterAllPodcasts")
        playlist.filterAudioVideoType = rs.int(forColumn: "filterAudioVideoType")
        playlist.filterDownloaded = rs.bool(forColumn: "filterDownloaded")
        playlist.filterFinished = rs.bool(forColumn: "filterFinished")
        playlist.filterNotDownloaded = rs.bool(forColumn: "filterNotDownloaded")
        playlist.filterPartiallyPlayed = rs.bool(forColumn: "filterPartiallyPlayed")
        playlist.filterStarred = rs.bool(forColumn: "filterStarred")
        playlist.filterUnplayed = rs.bool(forColumn: "filterUnplayed")
        playlist.filterHours = rs.int(forColumn: "filterHours")
        playlist.playlistName = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "playlistName")
        playlist.sortPosition = rs.int(forColumn: "sortPosition")
        playlist.sortType = rs.int(forColumn: "sortType")
        playlist.uuid = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "uuid")
        playlist.podcastUuids = DBUtils.nonNilStringFromColumn(resultSet: rs, columnName: "podcastUuids")
        playlist.autoDownloadLimit = rs.int(forColumn: "autoDownloadLimit")
        playlist.syncStatus = rs.int(forColumn: "syncStatus")
        playlist.wasDeleted = rs.bool(forColumn: "wasDeleted")
        playlist.filterDuration = rs.bool(forColumn: "filterDuration")
        playlist.longerThan = rs.int(forColumn: "longerThan")
        playlist.shorterThan = rs.int(forColumn: "shorterThan")
        playlist.manual = rs.bool(forColumn: "manual")
        playlist.showArchivedEpisodes = rs.bool(forColumn: "showArchivedEpisodes")
        playlist.playlistUpdateDate = DBUtils.convertDate(value: rs.double(forColumn: "playlistUpdateDate"))

        return playlist
    }
}
