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

    func testInitReportsTheMigrationErrorToTheLogger() throws {
        let logger = CapturingErrorLogger()

        _ = DataManager(dbQueue: try makeQueueWhereMigration77Fails(), logger: logger)

        XCTAssertEqual(logger.entries.count, 1)
        let entry = try XCTUnwrap(logger.entries.first)
        XCTAssertEqual((entry.error as? DatabaseMigrationError)?.step, 77)
        XCTAssertEqual((entry.error as NSError).code, Int(ResultCode.SQLITE_ERROR.rawValue))
        XCTAssertEqual(entry.context?["step"], "77")
        XCTAssertEqual(entry.context?["code"], "\(ResultCode.SQLITE_ERROR.rawValue)")
    }

    func testInitDoesNotLogWhenMigrationsSucceed() throws {
        let logger = CapturingErrorLogger()

        _ = DataManager(dbQueue: GRDBQueue(dbPool: try XCTUnwrap(DatabasePool.newTestDatabase())), logger: logger)

        XCTAssertTrue(logger.entries.isEmpty)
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

private final class CapturingErrorLogger: ErrorLogger {
    private(set) var entries: [(error: Error, context: [String: String]?)] = []

    func log(error: Error, context: [String: String]?) {
        entries.append((error, context))
    }
}
