import Foundation
import PocketCastsDataModel

public extension Episode {
    func populate(fromEpisode updateEpisode: RefreshEpisode) {
        title = updateEpisode.title
        uuid = updateEpisode.uuid ?? ""
        downloadUrl = updateEpisode.url
        episodeDescription = updateEpisode.episodeDescription
        detailedDescription = updateEpisode.detailedDescription
        fileType = updateEpisode.fileType
        sizeInBytes = updateEpisode.sizeInBytes ?? 0
        duration = updateEpisode.duration ?? 0
        episodeType = updateEpisode.episodeType
        seasonNumber = updateEpisode.seasonNumber ?? 0
        episodeNumber = updateEpisode.episodeNumber ?? 0
        publishedDate = JsonUtil.convert(jsonDate: updateEpisode.publishedDate)
        hlsUrl = updateEpisode.hlsUrl
    }
}

extension Episode {
    /// Sets the duration, size, and file type the episode doesn't have yet, and returns whether any changed
    func fillMissingFileInfo(duration: Double?, sizeInBytes: Int64?, fileType: String?) -> Bool {
        var changed = false
        if self.duration <= 0, let duration, duration > 0 {
            self.duration = duration
            changed = true
        }
        if self.sizeInBytes <= 0, let sizeInBytes, sizeInBytes > 0 {
            self.sizeInBytes = sizeInBytes
            changed = true
        }
        if self.fileType?.isEmpty ?? true, let fileType, !fileType.isEmpty {
            self.fileType = fileType
            changed = true
        }
        return changed
    }
}
