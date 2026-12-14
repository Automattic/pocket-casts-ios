import PocketCastsDataModel
import PocketCastsServer
import SwiftUI
import UIKit

extension UploadedViewController: UITableViewDataSource, UITableViewDelegate {
    func registerCells() {
        uploadsTable.register(UITableViewHeaderFooterView.self, forHeaderFooterViewReuseIdentifier: "StorageHeader")
        uploadsTable.register(UINib(nibName: "EpisodeCell", bundle: nil), forCellReuseIdentifier: "EpisodeCell")
    }

    func registerLongPress() {
        let longPressRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(tableLongPressed(_:)))
        uploadsTable.addGestureRecognizer(longPressRecognizer)
    }

    // MARK: TableView Datasource

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        uploadedEpisodes.count
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard let header = tableView.dequeueReusableHeaderFooterView(withIdentifier: "StorageHeader") else { return nil }
        configureStorageHeader(header)
        return header
    }

    func configureStorageHeader(_ header: UITableViewHeaderFooterView) {
        let usage = SubscriptionHelper.hasActiveSubscription() ? UploadedStorageHeaderView.Usage(
            fileCount: ServerSettings.customStorageNumFiles(),
            usedBytes: ServerSettings.customStorageUsed(),
            limitBytes: ServerSettings.customStorageUserLimit()
        ) : nil
        header.contentConfiguration = UIHostingConfiguration {
            UploadedStorageHeaderView(usage: usage) { [weak self] in self?.showUpgradeRequired() }
                .environmentObject(Theme.shared)
        }.margins(.all, 0)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "EpisodeCell", for: indexPath) as! EpisodeCell
        cell.hidesArtwork = false
        cell.playlist = .files
        let episode: BaseEpisode = uploadedEpisodes[indexPath.row] as BaseEpisode
        cell.populateFrom(episode: episode, tintColor: ThemeColor.primaryIcon01(), podcastUuid: episode.parentIdentifier())
        cell.shouldShowSelect = isMultiSelectEnabled
        if isMultiSelectEnabled {
            cell.showTick = selectedEpisodesContains(uuid: episode.uuid)
        }
        return cell
    }

    // MARK: - Selection

    func tableView(_ tableView: UITableView, willSelectRowAt indexPath: IndexPath) -> IndexPath? {
        guard uploadsTable.isEditing, !multiSelectGestureInProgress else { return indexPath }

        if selectedEpisodesContains(uuid: uploadedEpisodes[indexPath.row].uuid) {
            uploadsTable.delegate?.tableView?(uploadsTable, didDeselectRowAt: indexPath)
            return nil
        }
        return indexPath
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if isMultiSelectEnabled {
            let userEpisode = uploadedEpisodes[indexPath.row]

            if !multiSelectGestureInProgress {
                // If the episode is already selected move to the end of the array
                selectedEpisodesRemove(uuid: userEpisode.uuid)
            }

            if !multiSelectGestureInProgress || multiSelectGestureInProgress, !selectedEpisodesContains(uuid: userEpisode.uuid) {
                selectedEpisodes.append(userEpisode)
                // the cell below is optional because cellForRow only returns a cell if it's visible, and we don't need to tick cells that don't exist
                if let cell = uploadsTable.cellForRow(at: indexPath) as? EpisodeCell? {
                    cell?.showTick = true
                }
            }
        } else {
            let episode = uploadedEpisodes[indexPath.row]
            let detailController = UserEpisodeDetailViewController(episodeUuid: episode.uuid)
            detailController.playlist = .files
            detailController.delegate = self
            episodeDetailSelection.keepRowSelected(in: uploadsTable, forEpisode: episode.uuid, until: detailController)
            userEpisodeDetailVC = detailController
            detailController.present(from: self)
        }
    }

    func tableView(_ tableView: UITableView, didDeselectRowAt indexPath: IndexPath) {
        guard isMultiSelectEnabled else { return }
        let userEpisode = uploadedEpisodes[indexPath.row]
        if let index = selectedEpisodes.firstIndex(where: { $0.uuid == userEpisode.uuid }) {
            selectedEpisodes.remove(at: index)
            if let cell = tableView.cellForRow(at: indexPath) as? EpisodeCell {
                cell.showTick = false
            }
        }
    }

    // MARK: - multi select support

    func tableView(_ tableView: UITableView, shouldBeginMultipleSelectionInteractionAt indexPath: IndexPath) -> Bool {
        Settings.multiSelectGestureEnabled()
    }

    func tableView(_ tableView: UITableView, didBeginMultipleSelectionInteractionAt indexPath: IndexPath) {
        isMultiSelectEnabled = true
        multiSelectGestureInProgress = true
    }

    func tableViewDidEndMultipleSelectionInteraction(_ tableView: UITableView) {
        multiSelectGestureInProgress = false
    }

    // MARK: - Long Press Gesture

    @objc private func tableLongPressed(_ sender: UILongPressGestureRecognizer) {
        if sender.state == .began {
            let touchPoint = sender.location(in: uploadsTable)
            guard let indexPath = uploadsTable.indexPathForRow(at: touchPoint) else { return }
            if isMultiSelectEnabled {
                longPressSelectOptions(
                    for: indexPath,
                    in: uploadsTable,
                    statusBarStyle: preferredStatusBarStyle
                )
            } else {
                longPressMultiSelectIndexPath = indexPath
                isMultiSelectEnabled = true
            }
        }
    }
}
