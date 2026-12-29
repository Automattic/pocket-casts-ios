import Foundation

/// A schema migration that failed while the database was set up.
public struct DatabaseMigrationError: LocalizedError {
    /// The schema version the failed migration would have moved the database to.
    public let step: Int
    /// The SQLite result code.
    public let code: Int32
    /// The SQLite error message.
    public let message: String

    public var errorDescription: String? {
        "Schema update \(step) failed, code \(code): \(message)"
    }
}

extension DatabaseMigrationError: CustomNSError {
    public var errorCode: Int { Int(code) }
}
