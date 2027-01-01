import Foundation
import PocketCastsDataModel
import UIKit

@MainActor
protocol MultiSelectActionDelegate: AnyObject, Sendable {
    func multiSelectPresentingViewController() -> UIViewController
    func multiSelectedBaseEpisodes() -> [BaseEpisode]
    func multiSelectedUpNextEpisodes() -> [UpNextEpisode]?
    func multiSelectActionBegan(status: String)
    func multiSelectActionCompleted()
    var multiSelectViewSource: AnalyticsSource { get }
}
