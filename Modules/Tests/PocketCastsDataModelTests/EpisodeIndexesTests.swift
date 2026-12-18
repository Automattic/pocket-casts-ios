import XCTest
import GRDB
@testable import PocketCastsDataModel

final class EpisodeIndexesTests: DataManagerTestCase {

    private let expectedIndexes: Set<String> = [
        "episode_uuid",
        "episode_podcast_uuid",
        "episode_podcast_id",
        "episode_pub_date",
        "episode_episodeStatus",
        "episode_non_null_download_task_id"
    ]

    func testEpisodeIndexes() throws {
        try runWithDataManager { dataManager in
            XCTAssertEqual(try self.episodeIndexes(dataManager: dataManager), self.expectedIndexes)
        }
    }

    func testUuidIndexIsUnique() throws {
        try runWithDataManager { dataManager in
            let unique = try dataManager.dbQueue.dbPool.read { db in
                try Bool.fetchOne(db, sql: "SELECT \"unique\" FROM pragma_index_list(?) WHERE name = 'episode_uuid'", arguments: [DataManager.episodeTableName])
            }
            XCTAssertEqual(unique, true)
        }
    }

    func testMigrationDropsTheArchivedIndex() throws {
        let dbPool = try XCTUnwrap(DatabasePool.newTestDatabase())
        _ = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))
        try dbPool.write { db in
            try db.execute(sql: "CREATE INDEX episode_archived ON SJEpisode (archived)")
            try db.execute(sql: "PRAGMA user_version = 78")
        }

        let dataManager = DataManager(dbQueue: GRDBQueue(dbPool: dbPool))

        XCTAssertNil(dataManager.migrationError)
        XCTAssertEqual(try episodeIndexes(dataManager: dataManager), expectedIndexes)
    }

    // MARK: - Helpers

    private func episodeIndexes(dataManager: DataManager) throws -> Set<String> {
        try dataManager.dbQueue.dbPool.read { db in
            try Set(String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = ?", arguments: [DataManager.episodeTableName]))
        }
    }
}
