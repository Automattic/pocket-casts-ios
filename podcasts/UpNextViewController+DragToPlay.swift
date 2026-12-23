import PocketCastsDataModel
import PocketCastsUtils
import UIKit

/// Lets the user drag an episode from the queue onto the now playing row to start playing it.
///
/// `UICollectionView` only reports the index path a dragged item would land at, and we clamp that to the queue, so it
/// can't tell "first in the queue" from "on top of the now playing row". The finger's position does.
extension UpNextViewController {
    /// The state of the drag that's in progress.
    struct DragToPlay {
        let episode: BaseEpisode
        let originalIndex: Int
        /// Whether the finger is over the now playing row.
        var isOverNowPlaying = false
        /// Whether the episode was dropped on the now playing row, and is about to play.
        var isDropped = false
    }

    // MARK: - Drag lifecycle

    func beginDragToPlay() {
        guard FeatureFlag.upNextDragToPlay.enabled, !isMultiSelectEnabled,
              tableData.contains(.nowPlayingSection),
              let start = dragTouchTracker.startLocation,
              let indexPath = upNextList.indexPathForItem(at: start), tableData[safe: indexPath.section] == .upNextSection,
              let episode = PlaybackManager.shared.queue.episodeAt(index: indexPath.item) else { return }

        dragToPlay = DragToPlay(episode: episode, originalIndex: indexPath.item)
        updateDragToPlayTarget()
    }

    /// Call when the finger moves, and when the list scrolls under it.
    func updateDragToPlayTarget() {
        guard let drag = dragToPlay, !drag.isDropped else { return }

        let nowPlayingCell = nowPlayingCell
        let isOverNowPlaying = if let location = dragTouchTracker.currentLocation, let nowPlayingCell {
            cardFrame(of: nowPlayingCell).contains(location)
        } else {
            false
        }
        guard isOverNowPlaying != drag.isOverNowPlaying else { return }

        dragToPlay?.isOverNowPlaying = isOverNowPlaying
        if isOverNowPlaying, let nowPlayingCell {
            HapticsHelper.triggerDragToPlayHaptic()
            showDragToPlayOverlay(for: drag.episode, over: nowPlayingCell)
        } else {
            dragToPlayOverlay?.hide()
        }
    }

    func dragToPlayTouchEnded(cancelled: Bool) {
        guard let drag = dragToPlay else { return }

        guard drag.isOverNowPlaying, !cancelled else {
            cancelDragToPlay()
            return
        }

        dragToPlay?.isDropped = true
        // Let the list finish handling the end of the touch first.
        DispatchQueue.main.async { [weak self] in
            self?.playDroppedEpisode()
        }
    }

    func cancelDragToPlay() {
        // Once dropped, the episode is going to play even if the list reloads before that.
        guard let drag = dragToPlay, !drag.isDropped else { return }

        dragToPlay = nil
        dragToPlayOverlay?.hide()
    }

    /// Call before the list reloads, as the cells that the overlay is animating are about to be reused.
    func cancelDragToPlayBeforeReload() {
        guard dragToPlay?.isDropped != true else { return }

        dragToPlay = nil
        dragToPlayOverlay?.cancel()
    }

    private func playDroppedEpisode() {
        guard let drag = dragToPlay, drag.isDropped else { return }

        track(.upNextQueueEpisodeDraggedToPlay, properties: ["slots": drag.originalIndex + 1])

        // The list is reloaded below, so it doesn't need to react to the queue changing.
        isApplyingReorder = true
        playNow(drag.episode)
        isApplyingReorder = false

        updateListAfterDrop()
        // Cleared after updating the list, as a reload would otherwise remove the overlay.
        dragToPlay = nil
        dragToPlayOverlay?.settle { [weak self] in self?.nowPlayingCell }
        fadeInFirstQueuedEpisode()
    }

    private func updateListAfterDrop() {
        guard !isReorderInProgress, isListInSyncWithQueue else {
            reloadList()
            upNextList.layoutIfNeeded()
            return
        }

        // The list ignores `reloadData` while the rows are still moving out of the way of the dragged one, which happens
        // when it's dropped quickly. The number of rows is the same, so the visible ones can be reloaded instead.
        UIView.performWithoutAnimation {
            upNextList.reloadItems(at: upNextList.indexPathsForVisibleItems)
            upNextList.layoutIfNeeded()
        }
    }

    /// The episode that was playing goes to the space at the top of the queue that the dragged one leaves.
    private func fadeInFirstQueuedEpisode() {
        guard let section = tableData.firstIndex(of: .upNextSection),
              let cell = upNextList.cellForItem(at: IndexPath(item: 0, section: section)) else { return }

        cell.contentView.alpha = 0
        UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction) {
            cell.contentView.alpha = 1
        }
    }

    private func playNow(_ episode: BaseEpisode) {
        AnalyticsPlaybackHelper.shared.currentSource = .upNext
        PlaybackManager.shared.load(episode: episode, autoPlay: true, overrideUpNext: false)
    }

    // MARK: - Accessibility

    /// The equivalent of dragging the episode onto the now playing row, for VoiceOver.
    func playNowAccessibilityAction(for episode: BaseEpisode) -> UIAccessibilityCustomAction? {
        guard FeatureFlag.upNextDragToPlay.enabled, !isMultiSelectEnabled else { return nil }

        return UIAccessibilityCustomAction(name: L10n.upNextPlayNowAction) { [weak self] _ in
            guard let self, PlaybackManager.shared.queue.contains(episode: episode) else { return false }

            playNow(episode)
            return true
        }
    }

    // MARK: - Overlay

    private var draggedCell: PlayerCell? {
        upNextList.visibleCells.first { $0.configurationState.isReordering } as? PlayerCell
    }

    private var nowPlayingCell: UpNextNowPlayingCell? {
        guard let section = tableData.firstIndex(of: .nowPlayingSection) else { return nil }

        return upNextList.cellForItem(at: IndexPath(item: 0, section: section)) as? UpNextNowPlayingCell
    }

    /// The frame of the now playing card, in the list's coordinates.
    private func cardFrame(of cell: UpNextNowPlayingCell) -> CGRect {
        UpNextDragToPlayOverlayView.untransformedFrame(of: cell.roundedBackgroundView, in: upNextList)
    }

    private func showDragToPlayOverlay(for episode: BaseEpisode, over nowPlayingCell: UpNextNowPlayingCell) {
        guard let draggedCell else { return }

        if let dragToPlayOverlay, dragToPlayOverlay.showAgain(from: draggedCell, over: nowPlayingCell) { return }

        dragToPlayOverlay?.cancel()
        let overlay = UpNextDragToPlayOverlayView(episode: episode, themeOverride: themeOverride)
        overlay.show(in: upNextList, from: draggedCell, over: nowPlayingCell)
        dragToPlayOverlay = overlay
    }
}

// MARK: - Touch Tracker

/// Reports where the finger is without ever recognizing, so it doesn't affect the list's own gestures.
class PassiveTouchTracker: UIGestureRecognizer {
    private(set) var startLocation: CGPoint?
    private weak var touch: UITouch?

    var onMove: (() -> Void)?
    var onEnd: ((_ cancelled: Bool) -> Void)?

    /// The finger's current location in the recognizer's view.
    var currentLocation: CGPoint? {
        touch?.location(in: view)
    }

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touch == nil, let newTouch = touches.first else { return }
        touch = newTouch
        startLocation = newTouch.location(in: view)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        onMove?()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        finish(touches, cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        finish(touches, cancelled: true)
    }

    override func reset() {
        super.reset()
        touch = nil
        startLocation = nil
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }

    private func finish(_ touches: Set<UITouch>, cancelled: Bool) {
        guard let touch, touches.contains(touch) else { return }
        onEnd?(cancelled)
        self.touch = nil
        startLocation = nil
        state = .failed
    }
}
