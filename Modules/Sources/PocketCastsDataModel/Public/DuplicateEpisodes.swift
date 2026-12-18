import Foundation

/// What migration 80 found when it kept one row per episode uuid and made the uuid index unique.
public struct DuplicateEpisodesCleanup: Equatable, Sendable {
    /// Episode rows left after the migration
    public let episodes: Int
    /// Episode uuids that had more than one row
    public let duplicatedEpisodes: Int
    /// Rows deleted: all but one for each duplicated uuid
    public let removedRows: Int
    /// Rows of duplicated uuids whose `podcast_id` matched no podcast
    public let orphanedRows: Int
    /// Rows of duplicated uuids saved as hidden placeholders (`wasDeleted`)
    public let placeholderRows: Int
    /// How long the migration took, including rebuilding the uuid index
    public let duration: TimeInterval
}

/// Episodes that a single write would have saved as a second row with the same uuid,
/// posted as the object of `Notification.Name.duplicateEpisodeSavesPrevented`.
public struct DuplicateEpisodeSaves: Equatable, Sendable {
    /// Episodes saved as new that were already saved
    public let episodes: Int
    /// How many of the saved rows were hidden placeholders (`wasDeleted`)
    public let placeholders: Int
    /// How many of the saved rows were repaired with the podcast, visibility or statuses of the new episode
    public let repaired: Int
}

public extension Notification.Name {
    static let duplicateEpisodeSavesPrevented = Notification.Name("DataManager.DuplicateEpisodeSavesPrevented")
}
