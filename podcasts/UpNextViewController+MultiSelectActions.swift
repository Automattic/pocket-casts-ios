import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import UIKit

extension UpNextViewController: MultiSelectActionDelegate {
    func multiSelectPresentingViewController() -> UIViewController {
        self
    }

    func multiSelectedBaseEpisodes() -> [BaseEpisode] {
        selectedUpNextEpisodes.compactMap { DataManager.shared.findBaseEpisode(uuid: $0.episodeUuid) }
    }

    func multiSelectedUpNextEpisodes() -> [UpNextEpisode]? {
        selectedUpNextEpisodes
    }

    func multiSelectActionBegan(status: String) {
        multiSelectActionBar.setStatus(status: status)
    }

    func multiSelectActionCompleted() {
        isMultiSelectEnabled = false
    }

    var multiSelectViewSource: AnalyticsSource {
        analyticsSource
    }

    // MARK: - Long Press Multi Select Option Picker

    func showLongPressSelectOptions(indexPath: IndexPath) {
        longPressSelectOptions(
            for: indexPath,
            in: upNextList,
            firstIndexPath: IndexPath(item: 0, section: indexPath.section),
            themeOverride: themeOverride
        )
    }

    // MARK: - Selected Episode

    func selectedEpisodesContains(uuid: String) -> Bool {
        let selectedUuids = selectedUpNextEpisodes.map(\.episodeUuid)
        return selectedUuids.contains(uuid)
    }

    func selectedEpisodesRemove(uuid: String) {
        let selectedUuids = selectedUpNextEpisodes.map(\.episodeUuid)
        if let currentEpisodeIndex = selectedUuids.firstIndex(of: uuid) {
            selectedUpNextEpisodes.remove(at: currentEpisodeIndex)
        }
    }
}

extension UpNextViewController: MultiSelectGestureTracking {
    func multiSelectItemID(at indexPath: IndexPath) -> String? {
        guard tableData[safe: indexPath.section] == .upNextSection else { return nil }
        return DataManager.shared.upNextEpisodeAt(index: indexPath.item + 1)?.episodeUuid
    }

    func isMultiSelectItemSelected(_ uuid: String) -> Bool {
        selectedEpisodesContains(uuid: uuid)
    }
}
