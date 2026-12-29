import Foundation
import PocketCastsDataModel
import UIKit

@MainActor
protocol MultiSelectActionDelegate: AnyObject, Sendable {
    func multiSelectPresentingViewController() -> UIViewController
    func multiSelectedBaseEpisodes() -> [BaseEpisode]
    func multiSelectedPlayListEpisodes() -> [PlaylistEpisode]?
    func multiSelectedManualPlaylist() -> EpisodeFilter?
    func multiSelectActionBegan(status: String)
    func multiSelectActionCompleted()
    var multiSelectViewSource: AnalyticsSource { get }
}

extension MultiSelectActionDelegate {
    func multiSelectedManualPlaylist() -> EpisodeFilter? {
        nil
    }
}
