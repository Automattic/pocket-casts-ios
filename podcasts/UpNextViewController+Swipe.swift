import PocketCastsDataModel
import UIKit

extension UpNextViewController {
    func leadingSwipeActions(at indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let episode = swipeableEpisode(at: indexPath) else { return nil }

        let moveToTopAction = UIContextualAction(style: .normal, title: L10n.moveToTop) { [weak self] _, _, completionHandler in
            guard let self, isEpisode(episode, at: indexPath) else {
                completionHandler(false)
                return
            }

            Analytics.track(.episodeSwipeActionPerformed, properties: ["action": "up_next_move_up", "source": "up_next"])
            move(episode, from: indexPath, to: 0)
            completionHandler(true)
        }
        moveToTopAction.image = UIImage(named: "upnext-movetotop")
        moveToTopAction.backgroundColor = .systemIndigo

        let moveToBottomAction = UIContextualAction(style: .normal, title: L10n.moveToBottom) { [weak self] _, _, completionHandler in
            guard let self, isEpisode(episode, at: indexPath) else {
                completionHandler(false)
                return
            }

            move(episode, from: indexPath, to: PlaybackManager.shared.queue.upNextCount() - 1)
            Analytics.track(.episodeSwipeActionPerformed, properties: ["action": "up_next_move_down", "source": "up_next"])
            completionHandler(true)
        }
        moveToBottomAction.image = UIImage(named: "upnext-movetobottom")
        moveToBottomAction.backgroundColor = .systemOrange

        return UISwipeActionsConfiguration(actions: [moveToTopAction, moveToBottomAction])
    }

    func trailingSwipeActions(at indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let episode = swipeableEpisode(at: indexPath) else { return nil }

        let deleteAction = UIContextualAction(style: .destructive, title: L10n.remove) { [weak self] _, _, completionHandler in
            guard let self, isEpisode(episode, at: indexPath) else {
                completionHandler(false)
                return
            }

            remove(episode, at: indexPath)
            completionHandler(true)
        }
        deleteAction.image = UIImage(named: "episode-removenext")
        deleteAction.accessibilityLabel = L10n.removeFromUpNext

        guard let episode = episode as? Episode else {
            return UISwipeActionsConfiguration(actions: [deleteAction])
        }

        let addToPlaylistAction = UIContextualAction(style: .normal, title: L10n.playlistManualEpisodeAddToPlaylist) { [weak self] _, _, completionHandler in
            guard let self else {
                completionHandler(false)
                return
            }

            addToPlaylist(episode)
            completionHandler(true)
        }
        addToPlaylistAction.image = UIImage(named: "playlist-add-episode")
        addToPlaylistAction.backgroundColor = .systemBlue

        return UISwipeActionsConfiguration(actions: [deleteAction, addToPlaylistAction])
    }

    private func swipeableEpisode(at indexPath: IndexPath) -> BaseEpisode? {
        guard !isMultiSelectEnabled, tableData[safe: indexPath.section] == .upNextSection else { return nil }

        return PlaybackManager.shared.queue.episodeAt(index: indexPath.item)
    }

    private func isEpisode(_ episode: BaseEpisode, at indexPath: IndexPath) -> Bool {
        guard PlaybackManager.shared.queue.episodeAt(index: indexPath.item)?.uuid == episode.uuid else {
            reloadList()
            return false
        }

        return true
    }

    private func move(_ episode: BaseEpisode, from indexPath: IndexPath, to row: Int) {
        let isInSync = upNextList.numberOfItems(inSection: indexPath.section) == PlaybackManager.shared.queue.upNextCount()

        PlaybackManager.shared.queue.move(episode: episode, to: row, fireNotification: false)

        guard isInSync, !isReorderInProgress else {
            reloadList()
            return
        }
        guard row != indexPath.item else { return }

        upNextList.performBatchUpdates {
            upNextList.deleteItems(at: [indexPath])
            upNextList.insertItems(at: [IndexPath(item: row, section: indexPath.section)])
        }
    }

    private func remove(_ episode: BaseEpisode, at indexPath: IndexPath) {
        let displayedItemCount = upNextList.numberOfItems(inSection: indexPath.section)

        PlaybackManager.shared.removeIfPlayingOrQueued(episode: episode, fireNotification: true, userInitiated: true)
        Analytics.track(.episodeSwipeActionPerformed, properties: ["action": "delete", "source": "up_next"])

        let remainingEpisodes = PlaybackManager.shared.queue.upNextCount()
        displayedUpNextCount = remainingEpisodes

        if remainingEpisodes > 0, displayedItemCount == remainingEpisodes + 1, !isReorderInProgress {
            upNextList.deleteItems(at: [indexPath])
        } else {
            reloadList() // if they delete the very last episode, reload to get the empty up next cell
        }

        if remainingEpisodes == 0 {
            updateNavBarButtons()
        }
    }

    private func addToPlaylist(_ episode: Episode) {
        Analytics.track(
            .episodeSwipeActionPerformed,
            properties: [
                "action": "add_to_playlist",
                "source": "up_next"
            ]
        )
        let presentModal: () -> Void = { [weak self] in
            NavigationManager.shared.navigateTo(
                NavigationManager.manualPlaylistsChooserKey,
                data: [
                    NavigationManager.manualPlaylistsChooserEpisodeKey: episode,
                    NavigationManager.manualPlaylistsChooserRootKey: self as Any
                ]
            )
        }
        if presentingViewController is PlayerContainerViewController {
            dismiss(animated: true, completion: presentModal)
        } else {
            presentModal()
        }
    }
}
