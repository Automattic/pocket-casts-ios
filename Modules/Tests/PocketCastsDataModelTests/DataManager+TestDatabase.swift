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
