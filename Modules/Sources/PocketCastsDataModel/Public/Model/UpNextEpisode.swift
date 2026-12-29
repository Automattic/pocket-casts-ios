import Foundation

public class UpNextEpisode: Equatable, Hashable {
    public var id = 0 as Int64
    public var episodePosition = 0 as Int32
    public var episodeUuid = ""
    public var title = ""
    public var podcastUuid = ""

    public init() {}

    public static func == (lhs: UpNextEpisode, rhs: UpNextEpisode) -> Bool {
        lhs.episodeUuid == rhs.episodeUuid
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(episodeUuid)
    }
}
