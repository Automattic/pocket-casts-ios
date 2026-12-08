import UIKit

public class EpisodeHeader {
    public var uuid: String?
    public var episodeDescription: String?
    public var publishedDate: Date?
    public var title: String?
    public var sizeInBytes: Int64?
    public var fileType: String?
    public var duration: Double?
    public var downloadUrl: String?

    public init(refreshEpisode: RefreshEpisode) {
        uuid = refreshEpisode.uuid
        episodeDescription = refreshEpisode.episodeDescription ?? refreshEpisode.detailedDescription
        title = refreshEpisode.title
        sizeInBytes = refreshEpisode.sizeInBytes
        fileType = refreshEpisode.fileType
        duration = refreshEpisode.duration
        downloadUrl = refreshEpisode.url

        publishedDate = JsonUtil.convert(jsonDate: refreshEpisode.publishedDate)
    }
}
