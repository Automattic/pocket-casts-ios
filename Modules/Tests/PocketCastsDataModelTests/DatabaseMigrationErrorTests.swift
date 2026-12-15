import GRDB
import XCTest
@testable import PocketCastsDataModel

final class DatabaseMigrationErrorTests: XCTestCase {

    func testMigrationErrorIsNilWhenMigrationsSucceed() {
        let dataManager = DataManager.newTestDataManager()

        XCTAssertNil(dataManager.migrationError)
    }

    func testMigrationErrorReportsTheFailedStep() throws {
        let dataManager = DataManager(dbQueue: try makeQueueWhereMigration77Fails())

        let migrationError = try XCTUnwrap(dataManager.migrationError)
        XCTAssertEqual(migrationError.step, 77)
        XCTAssertEqual(migrationError.code, ResultCode.SQLITE_ERROR.rawValue)
        XCTAssertTrue(migrationError.message.contains("duplicate column name"), migrationError.message)
    }

    // MARK: - Helpers

    /// Returns a queue for a migrated database with its schema version set back to 76.
    /// Migration 77 adds `SJPodcast.networkListId`, which already exists, so running it again fails.
    private func makeQueueWhereMigration77Fails() throws -> GRDBQueue {
        let dbPool = try XCTUnwrap(DatabasePool.newTestDatabase())
        let dbQueue = GRDBQueue(dbPool: dbPool)
        _ = DataManager(dbQueue: dbQueue)
        try dbPool.write { try $0.execute(sql: "PRAGMA user_version = 76") }
        return dbQueue
    }
}
