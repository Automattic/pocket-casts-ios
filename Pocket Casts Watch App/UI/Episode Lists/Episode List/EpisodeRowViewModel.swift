import Foundation
import Observation
import PocketCastsDataModel
import PocketCastsUtils

@Observable
final class EpisodeRowViewModel: EpisodeViewModel, Identifiable {
    let id: String

    private(set) var displayInfo = ""
    private(set) var accessibilityInfo = ""
    private(set) var downloadStatusIconName: String?

    var isDownloading: Bool {
        episode.downloading() || downloadProgress != nil
    }

    override init(episode: BaseEpisode) {
        id = episode.uuid
        super.init(episode: episode)
    }

    override func updateDerivedState() {
        var informationLabel = [String]()
        var accessibilityLabel = [episode.title ?? ""]

        if let publishedDate = episode.publishedDate {
            let info = DateFormatHelper.shared.shortLocalizedFormat(publishedDate)
            informationLabel.append(info)
            accessibilityLabel.append(info)
        }

        let info: String
        let statusText: String?
        switch DownloadStatus(rawValue: episode.episodeStatus) {
        case .downloaded:
            self.downloadStatusIconName = "episodedownloaded"
            info = episode.displayableTimeLeft()
            statusText = L10n.statusDownloaded
        case .downloading:
            self.downloadStatusIconName = nil
            info = episode.displayableInfo(includeSize: false)
            statusText = L10n.statusDownloading
        case .downloadFailed:
            self.downloadStatusIconName = "downloadfailed"
            informationLabel = []
            accessibilityLabel = [L10n.downloadFailed]
            info = episode.displayableInfo(includeSize: false)
            statusText = nil
        default:
            self.downloadStatusIconName = nil
            info = episode.displayableInfo(includeSize: false)
            statusText = L10n.statusNotDownloaded
        }

        informationLabel.append(info)
        accessibilityLabel.append(info)

        if let statusText {
            accessibilityLabel.append(statusText)
        }

        self.displayInfo = informationLabel.joined(separator: " • ")
        self.accessibilityInfo = accessibilityLabel.joined(separator: " , ")
    }
}
