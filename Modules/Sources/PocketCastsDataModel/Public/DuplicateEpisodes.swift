import Foundation

/// The episodes saved more than once under the same uuid, read without changing anything.
public struct DuplicateEpisodesScan: Equatable, Sendable {
    /// Episode rows in the table
    public let episodes: Int
    /// Episode uuids that have more than one row
    public let duplicatedEpisodes: Int
    /// Rows a cleanup keeping one row per uuid would delete
    public let duplicateRows: Int
    /// Rows of duplicated uuids whose `podcast_id` matches no podcast
    public let orphanedRows: Int
    /// Rows of duplicated uuids saved as hidden placeholders (`wasDeleted`)
    public let placeholderRows: Int
    /// Duplicated uuids with more than one row the user interacted with, so keeping one row would lose some of it
    public let conflictingEpisodes: Int
    /// How long finding and counting the duplicates took
    public let scanDuration: TimeInterval
    /// How long reading and sorting every uuid took, a proxy for how long building a unique index on them would take
    public let sortDuration: TimeInterval
}

/// Episodes that a single write saved as a second row for a uuid that already had one,
/// posted as the object of `Notification.Name.duplicateEpisodeSavesDetected`.
public struct DuplicateEpisodeSaves: Equatable, Sendable {
    /// Episodes saved as new that were already saved
    public let episodes: Int
    /// How many of the rows already saved were hidden placeholders (`wasDeleted`)
    public let placeholders: Int
}

public extension Notification.Name {
    static let duplicateEpisodeSavesDetected = Notification.Name("DataManager.DuplicateEpisodeSavesDetected")
}
