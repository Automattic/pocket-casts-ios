import SQLite3
import GRDB
import Foundation
@testable import PocketCastsDataModel
import PocketCastsUtils

extension DatabasePool {
    enum TestError: Error {
        case dbFolderPathFailure
    }

    static var currentDatabasePool: DatabasePool?

    static func newTestDatabase(databaseName: String? = nil) throws -> DatabasePool? {
        var config = Configuration()
        config.busyMode = .timeout(10)

        let documentsPath = NSSearchPathForDirectoriesInDomains(.applicationSupportDirectory, .userDomainMask, true).last as NSString?
        guard let dbFolderPath = documentsPath?.appendingPathComponent("Pocket Casts") as? NSString else {
            throw TestError.dbFolderPathFailure
        }

        if !FileManager.default.fileExists(atPath: dbFolderPath as String) {
            try FileManager.default.createDirectory(atPath: dbFolderPath as String, withIntermediateDirectories: true)
        }

        let dbPath = dbFolderPath.appendingPathComponent(databaseName ?? "podcast_testDB_GRDB.sqlite3")
        if databaseName == nil && FileManager.default.fileExists(atPath: dbPath) {
            try FileManager.default.removeItem(atPath: dbPath)
        }

        // Close any previous connection
        try! currentDatabasePool?.close()

        currentDatabasePool = try! DatabasePool(path: dbPath, configuration: config)

        return currentDatabasePool!
    }
}

extension DataManager {
    static func newTestDataManager() -> DataManager {
        try! DataManager(dbQueue: GRDBQueue(dbPool: DatabasePool.newTestDatabase()!))
    }
}

extension DataManager {
    /// Saves `episode` as one more row for its uuid, in a database whose uuid index is plain again, as it stays when migration 80 fails.
    func insertDuplicate(_ episode: Episode) throws {
        try dbQueue.dbPool.write { db in
            try db.allowDuplicateEpisodeUuids()
            episode.id = try Int64.fetchOne(db, sql: "SELECT COALESCE(MAX(id), 0) + 1 FROM \(DataManager.episodeTableName)") ?? 1
            try episode.insert(db)
        }
    }
}

extension Database {
    /// Replaces the unique uuid index with the plain one it was before migration 80, so that tests can save an episode twice.
    func allowDuplicateEpisodeUuids() throws {
        try execute(sql: "DROP INDEX IF EXISTS episode_uuid; CREATE INDEX episode_uuid ON SJEpisode (uuid)")
    }
}
