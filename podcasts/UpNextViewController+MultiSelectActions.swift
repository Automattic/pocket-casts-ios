import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import UIKit

extension UpNextViewController: MultiSelectActionDelegate {
    func multiSelectPresentingViewController() -> UIViewController {
        self
    }

    func multiSelectedBaseEpisodes() -> [BaseEpisode] {
        selectedPlayListEpisodes.compactMap { DataManager.shared.findBaseEpisode(uuid: $0.episodeUuid) }
    }

    func multiSelectedPlayListEpisodes() -> [PlaylistEpisode]? {
        selectedPlayListEpisodes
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
        let selectedUuids = selectedPlayListEpisodes.map(\.episodeUuid)
        return selectedUuids.contains(uuid)
    }

    func selectedEpisodesRemove(uuid: String) {
        let selectedUuids = selectedPlayListEpisodes.map(\.episodeUuid)
        if let currentEpisodeIndex = selectedUuids.firstIndex(of: uuid) {
            selectedPlayListEpisodes.remove(at: currentEpisodeIndex)
        }
    }
}

extension UpNextViewController: MultiSelectGestureTracking {
    func multiSelectItemID(at indexPath: IndexPath) -> String? {
        guard tableData[safe: indexPath.section] == .upNextSection else { return nil }
        return DataManager.shared.playlistEpisodeAt(index: indexPath.item + 1)?.episodeUuid
    }

    func isMultiSelectItemSelected(_ uuid: String) -> Bool {
        selectedEpisodesContains(uuid: uuid)
    }
}
