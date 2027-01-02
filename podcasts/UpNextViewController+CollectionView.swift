import PocketCastsDataModel
import PocketCastsUtils
import PocketCastsServer
import SwiftUI

extension UpNextViewController: UICollectionViewDelegate, UICollectionViewDataSource {
    // MARK: - Layout

    func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, environment in
            var configuration = UICollectionLayoutListConfiguration(appearance: .plain)
            configuration.backgroundColor = .clear
            configuration.showsSeparators = false
            configuration.headerTopPadding = 0
            configuration.leadingSwipeActionsConfigurationProvider = { [weak self] indexPath in
                self?.leadingSwipeActions(at: indexPath)
            }
            configuration.trailingSwipeActionsConfigurationProvider = { [weak self] indexPath in
                self?.trailingSwipeActions(at: indexPath)
            }

            let section = NSCollectionLayoutSection.list(using: configuration, layoutEnvironment: environment)
            section.contentInsetsReference = .safeArea
            let isUpNextSection = self?.tableData[safe: sectionIndex] == .upNextSection
            section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: isUpNextSection ? 20 : 1, trailing: 0)
            let headerSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(self?.headerHeight(forSection: sectionIndex) ?? 1))
            section.boundarySupplementaryItems = [
                NSCollectionLayoutBoundarySupplementaryItem(layoutSize: headerSize, elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
            ]
            return section
        }
    }

    private func headerHeight(forSection section: Int) -> CGFloat {
        switch tableData[safe: section] {
        case .upNextSection:
            return UIFontMetrics(forTextStyle: .footnote).scaledValue(for: 48)
        case .nowPlayingSection, nil:
            return 16
        }
    }

    // MARK: - CollectionView DataSource

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        tableData.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        let section = tableData[section]
        switch section {
        case .nowPlayingSection:
            return 1
        case .upNextSection:
            return max(displayedUpNextCount, 1)
        }
    }

    // MARK: - Section Headers

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let view = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: UpNextViewController.sectionHeader, for: indexPath) as! UpNextSectionHeaderView
        guard tableData[indexPath.section] == .upNextSection, tableData.count > 1 else {
            view.setContent(nil)
            return view
        }

        view.setContent(headerView)

        updateTimeRemainingLabel()

        shuffleButton.isHidden = PlaybackManager.shared.queue.upNextCount == 0
        if FeatureFlag.upNextSort.enabled {
            sortButton.isHidden = PlaybackManager.shared.queue.upNextCount == 0
        }
        return view
    }

    // MARK: - Cell Population

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let section = tableData[indexPath.section]
        if section == .nowPlayingSection {
            let nowPlayingCell = collectionView.dequeueReusableCell(withReuseIdentifier: UpNextViewController.nowPlayingCell, for: indexPath) as! UpNextNowPlayingCell
            nowPlayingCell.themeOverride = themeOverride
            if let episode = PlaybackManager.shared.currentEpisode {
                nowPlayingCell.populateFrom(episode: episode)
            }
            return nowPlayingCell
        }

        if displayedUpNextCount == 0 {
            let emptyCell = collectionView.dequeueReusableCell(withReuseIdentifier: UpNextViewController.emptyStateCell, for: indexPath) as! UICollectionViewListCell
            emptyCell.backgroundConfiguration = .clear()
            emptyCell.contentConfiguration = EmptyStateCell.makeContentConfiguration(
                title: L10n.upNextEmptyTitle,
                message: L10n.upNextEmptyDescription,
                icon: { Image("upnext") },
                actions: [
                    .init(title: L10n.goToDiscover) {
                        Analytics.track(.upNextDiscoverButtonTapped)
                        NavigationManager.shared.navigateTo(.discoverPage())
                    }
                ])
            return emptyCell
        }

        let playerCell = collectionView.dequeueReusableCell(withReuseIdentifier: UpNextViewController.playerCell, for: indexPath) as! PlayerCell
        playerCell.themeOverride = themeOverride

        if let episode = PlaybackManager.shared.queue.episodeAt(index: indexPath.item) {
            playerCell.populateFrom(episode: episode)
        }
        updateSelectionState(of: playerCell, at: indexPath)
        return playerCell
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        guard let playerCell = cell as? PlayerCell else { return }

        updateSelectionState(of: playerCell, at: indexPath)
    }

    func updatePlayNowAccessibilityAction(of cell: PlayerCell, at indexPath: IndexPath) {
        let episode = PlaybackManager.shared.queue.episodeAt(index: indexPath.item)
        cell.playNowAccessibilityAction = episode.flatMap { playNowAccessibilityAction(for: $0) }
    }

    private func updateSelectionState(of cell: PlayerCell, at indexPath: IndexPath) {
        cell.shouldShowSelect(show: isMultiSelectEnabled, animate: false)
        updatePlayNowAccessibilityAction(of: cell, at: indexPath)
        if let episode = PlaybackManager.shared.queue.episodeAt(index: indexPath.item) {
            cell.showTick = selectedEpisodesContains(uuid: episode.uuid)
        }
    }

    // MARK: - Selection

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        guard tableData[indexPath.section] == .upNextSection else {
            return !multiSelectGestureInProgress
        }
        guard !multiSelectGestureInProgress else { return true }

        if let episode = DataManager.shared.upNextEpisodeAt(index: indexPath.item + 1) {
            if selectedEpisodesContains(uuid: episode.episodeUuid) {
                self.collectionView(collectionView, didDeselectItemAt: indexPath)
                return false
            }
            return true
        }
        return false
    }

    func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool {
        tableData[indexPath.section] == .nowPlayingSection || PlaybackManager.shared.queue.upNextCount > 0
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if isMultiSelectEnabled, tableData[indexPath.section] == .upNextSection {
            if let episode = DataManager.shared.upNextEpisodeAt(index: indexPath.item + 1) {
                if !multiSelectGestureInProgress {
                    // If the episode is already selected move to the end of the array
                    selectedEpisodesRemove(uuid: episode.episodeUuid)
                }

                if !multiSelectGestureInProgress || multiSelectGestureInProgress, !selectedEpisodesContains(uuid: episode.episodeUuid) {
                    selectedUpNextEpisodes.append(episode)
                    // cellForItem only returns a cell if it's visible, and we don't need to tick cells that don't exist
                    (collectionView.cellForItem(at: indexPath) as? PlayerCell)?.setShowTick(true, animated: true)
                }
            }
        } else {
            collectionView.deselectItem(at: indexPath, animated: true)
            let section = tableData[indexPath.section]

            if section == .nowPlayingSection {
                track(.upNextNowPlayingTapped)

                dismiss(animated: true, completion: {
                    if let miniPlayer = UIApplication.shared.appDelegate()?.miniPlayer(), miniPlayer.playerOpenState == .closed {
                        UIApplication.shared.appDelegate()?.miniPlayer()?.openFullScreenPlayer()
                    }
                })

                return
            }

            guard let episode = PlaybackManager.shared.queue.episodeAt(index: indexPath.item) else { return }

            let playOnTap = Settings.playUpNextOnTap

            track(.upNextQueueEpisodeTapped, properties: ["will_play": playOnTap])

            if playOnTap {
                AnalyticsPlaybackHelper.shared.currentSource = .upNext
                PlaybackManager.shared.load(episode: episode, autoPlay: true, overrideUpNext: false)
            } else {
                showEpisodeDetailViewController(for: episode)
            }
        }
    }

    func collectionView(_ collectionView: UICollectionView, didDeselectItemAt indexPath: IndexPath) {
        if let episode = DataManager.shared.upNextEpisodeAt(index: indexPath.item + 1), let index = selectedUpNextEpisodes.firstIndex(of: episode) {
            selectedUpNextEpisodes.remove(at: index)
            (collectionView.cellForItem(at: indexPath) as? PlayerCell)?.setShowTick(false, animated: true)
        }
    }

    // MARK: - Rearrange

    func collectionView(_ collectionView: UICollectionView, canMoveItemAt indexPath: IndexPath) -> Bool {
        tableData[indexPath.section] == .upNextSection && PlaybackManager.shared.queue.upNextCount > 0
    }

    func collectionView(_ collectionView: UICollectionView, moveItemAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        // An episode dropped on the now playing row starts playing instead of moving in the queue.
        if sourceIndexPath == destinationIndexPath || isDiscardingReorder || dragToPlay?.isDropped == true { return }

        let playQueue = PlaybackManager.shared.queue

        isApplyingReorder = true
        playQueue.moveEpisode(from: sourceIndexPath.item, to: destinationIndexPath.item)
        isApplyingReorder = false

        // This logic is reversed because the lower the row number the higher it is in the queue
        let didMoveUp = destinationIndexPath.item < sourceIndexPath.item
        let slots = abs(destinationIndexPath.item - sourceIndexPath.item)
        let isTop = destinationIndexPath.item == 0

        track(.upNextQueueReordered, properties: ["direction": didMoveUp ? "up" : "down", "slots": slots, "is_next": isTop])
    }

    func collectionView(_ collectionView: UICollectionView, targetIndexPathForMoveOfItemFromOriginalIndexPath originalIndexPath: IndexPath, atCurrentIndexPath currentIndexPath: IndexPath, toProposedIndexPath proposedIndexPath: IndexPath) -> IndexPath {
        if tableData[proposedIndexPath.section] == .upNextSection {
            return proposedIndexPath
        }

        return IndexPath(item: 0, section: originalIndexPath.section)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateDragToPlayTarget()
    }

    // MARK: - Multiselect

    func collectionView(_ collectionView: UICollectionView, shouldBeginMultipleSelectionInteractionAt indexPath: IndexPath) -> Bool {
        tableData[indexPath.section] == .upNextSection && PlaybackManager.shared.queue.upNextCount > 0 && Settings.multiSelectGestureEnabled()
    }

    func collectionView(_ collectionView: UICollectionView, didBeginMultipleSelectionInteractionAt indexPath: IndexPath) {
        if isMultiSelectEnabled == false {
            isMultiSelectEnabled = true
        }
        multiSelectGestureInProgress = true
    }

    func collectionViewDidEndMultipleSelectionInteraction(_ collectionView: UICollectionView) {
        multiSelectGestureInProgress = false
    }

    // MARK: - Helper Functions

    func refreshSections() {
        var sections: [sections] = [.upNextSection]

        if let _ = PlaybackManager.shared.currentEpisode {
            sections.insert(.nowPlayingSection, at: 0)
        }
        tableData = sections
        displayedUpNextCount = PlaybackManager.shared.queue.upNextCount
    }

    @objc func reloadList() {
        cancelDragToPlayBeforeReload()
        if isReorderInProgress {
            isDiscardingReorder = true
            upNextList.endInteractiveMovement()
            isDiscardingReorder = false
        }
        refreshSections()
        upNextList.reloadData()
    }

    @objc func upNextChanged(_ notification: Notification? = nil) {
        if isMultiSelectEnabled {
            let upNextUuids = Set(DataManager.shared.allUpNextPlaylistEpisodes().map(\.episodeUuid))
            selectedUpNextEpisodes.removeAll { !upNextUuids.contains($0.episodeUuid) }

            if let currentUuid = PlaybackManager.shared.currentEpisode?.uuid {
                selectedEpisodesRemove(uuid: currentUuid)
            }
            if upNextUuids.isEmpty {
                isMultiSelectEnabled = false
            }
        }
        // this method is sometimes called during a re-arrange animation. For whatever weird reason doing this as part of that operation causes the list to flash.
        // This is only when the Lottie animation in the the now playing cell is running, so before removing this call, test that case
        let isListAlreadyUpdated = isApplyingReorder || notification?.name == Constants.Notifications.upNextEpisodeRemoved
        DispatchQueue.main.async {
            self.updateNavBarButtons()
            if isListAlreadyUpdated, self.isListInSyncWithQueue {
                self.updateTimeRemainingLabel()
            } else {
                self.reloadList()
            }
        }
    }

    var isListInSyncWithQueue: Bool {
        let queueCount = PlaybackManager.shared.queue.upNextCount
        return queueCount > 0 && displayedUpNextCount == queueCount
    }

    @objc func appDidBecomeActive() {
        // there's a weird issue with the drag handle tints disappearing on the app coming back from being backgrounded, so reload the list in that case
        self.reloadList()
    }

    @objc func listLongPressed(_ sender: UILongPressGestureRecognizer) {
        let touchPoint = sender.location(in: upNextList)
        guard let indexPath = upNextList.indexPathForItem(at: touchPoint), tableData[indexPath.section] == .upNextSection,
              let episode = PlaybackManager.shared.queue.episodeAt(index: indexPath.item) else { return }

        if sender.state == .began {
            if isMultiSelectEnabled {
                showLongPressSelectOptions(indexPath: indexPath)
            } else if !Settings.playUpNextOnTap {
                AnalyticsPlaybackHelper.shared.currentSource = .upNext
                PlaybackActionHelper.play(episode: episode)
                track(.upNextQueueEpisodeLongPressed, properties: ["will_play": true])
            } else {
                showEpisodeDetailViewController(for: episode)
                track(.upNextQueueEpisodeLongPressed, properties: ["will_play": false])
            }
        }
    }
}

// MARK: - Section Header

class UpNextSectionHeaderView: UICollectionReusableView {
    private weak var content: UIView?

    func setContent(_ view: UIView?) {
        if content !== view, content?.superview === self {
            content?.removeFromSuperview()
        }
        content = view

        guard let view else { return }
        view.frame = bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(view)
    }
}
