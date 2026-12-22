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
            // The overlay stands in for the dragged cell, which would otherwise stick out from behind it.
            draggedCell?.setFadedOut(true)
        } else {
            hideDragToPlayOverlay()
        }
    }

    func dragToPlayTouchEnded(cancelled: Bool) {
        guard let drag = dragToPlay else { return }

        guard drag.isOverNowPlaying, !cancelled else {
            cancelDragToPlay()
            return
        }

        dragToPlay?.isDropped = true
        // Stays faded out until the list reloads, as the list animates it into the queue but the episode is going to the now playing row.
        let draggedCell = draggedCell
        // Let the list finish handling the end of the touch first.
        DispatchQueue.main.async { [weak self] in
            self?.playDroppedEpisode()
            draggedCell?.setFadedOut(false, animated: false)
        }
    }

    func cancelDragToPlay() {
        // Once dropped, the episode is going to play even if the list reloads before that.
        guard let drag = dragToPlay, !drag.isDropped else { return }

        dragToPlay = nil
        hideDragToPlayOverlay()
    }

    private func playDroppedEpisode() {
        guard let drag = dragToPlay, drag.isDropped else { return }

        track(.upNextQueueEpisodeDraggedToPlay, properties: ["slots": drag.originalIndex + 1])

        // The list is reloaded below, so it doesn't need to react to the queue changing.
        isApplyingReorder = true
        playNow(drag.episode)
        isApplyingReorder = false

        UIView.transition(with: upNextList, duration: 0.25, options: [.transitionCrossDissolve, .allowUserInteraction]) {
            self.dragToPlay = nil
            self.dragToPlayOverlay?.removeFromSuperview()
            self.dragToPlayOverlay = nil
            self.reloadList()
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
        cell.roundedBackgroundView.convert(cell.roundedBackgroundView.bounds, to: upNextList)
    }

    private func showDragToPlayOverlay(for episode: BaseEpisode, over cell: UpNextNowPlayingCell) {
        dragToPlayOverlay?.removeFromSuperview()

        let artworkFrame = cell.podcastImage.convert(cell.podcastImage.bounds, to: cell.roundedBackgroundView)
        let overlay = UpNextDragToPlayOverlayView(episode: episode, artworkFrame: artworkFrame, themeOverride: themeOverride)
        overlay.frame = cardFrame(of: cell)
        // Above the dragged cell, which would otherwise cover the row.
        overlay.layer.zPosition = 10_000
        overlay.alpha = 0
        overlay.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
        upNextList.addSubview(overlay)
        dragToPlayOverlay = overlay

        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            overlay.alpha = 1
            overlay.transform = .identity
        }
    }

    private func hideDragToPlayOverlay() {
        guard let overlay = dragToPlayOverlay else { return }

        draggedCell?.setFadedOut(false)
        dragToPlayOverlay = nil
        UIView.animate(withDuration: 0.15, delay: 0, options: [.beginFromCurrentState, .curveEaseIn]) {
            overlay.alpha = 0
        } completion: { _ in
            overlay.removeFromSuperview()
        }
    }
}

// MARK: - Overlay View

/// Covers the now playing row while an episode is held over it, to say that letting go plays that episode.
class UpNextDragToPlayOverlayView: UIView {
    /// - Parameter artworkFrame: Where the row shows its artwork, so it stays in place when the episode starts playing.
    init(episode: BaseEpisode, artworkFrame: CGRect, themeOverride: Theme.ThemeType?) {
        super.init(frame: .zero)

        // The same background as the now playing card.
        let activeTheme = themeOverride ?? Theme.shared.activeTheme
        let backgroundStyle: ThemeStyle = activeTheme == .rosé ? .primaryUi02Active : .primaryField01
        let secondaryColor = AppTheme.colorForStyle(.primaryText02, themeOverride: themeOverride)

        isUserInteractionEnabled = false
        backgroundColor = AppTheme.colorForStyle(.primaryUi02, themeOverride: themeOverride)
        layer.cornerRadius = 12
        clipsToBounds = true

        // On top of an opaque color, as some themes' card background is translucent.
        let cardBackgroundView = UIView()
        cardBackgroundView.backgroundColor = AppTheme.colorForStyle(backgroundStyle, themeOverride: themeOverride)
        cardBackgroundView.frame = bounds
        cardBackgroundView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(cardBackgroundView)

        let artwork = PodcastImageView(frame: artworkFrame)
        if let episode = episode as? Episode {
            artwork.setPodcast(uuid: episode.podcastUuid, size: .list)
        } else if let episode = episode as? UserEpisode {
            artwork.setUserEpisode(uuid: episode.uuid, size: .list)
        }
        artwork.translatesAutoresizingMaskIntoConstraints = false
        addSubview(artwork)

        let font = UIFont.font(ofSize: 13, weight: .semibold, scalingWith: .footnote)
        let icon = UIImageView(image: UIImage(systemName: "play.fill", withConfiguration: UIImage.SymbolConfiguration(font: font)))
        icon.tintColor = secondaryColor
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)

        let label = UILabel()
        label.text = L10n.upNextDragToPlayRelease
        label.font = font
        label.textColor = secondaryColor
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5

        let title = UILabel()
        title.text = episode.displayableTitle()
        title.font = UIFont.font(ofSize: 15, weight: .medium, scalingWith: .subheadline)
        title.textColor = AppTheme.colorForStyle(.primaryText01, themeOverride: themeOverride)

        let actionStackView = UIStackView(arrangedSubviews: [icon, label])
        actionStackView.spacing = 6
        actionStackView.alignment = .center

        let stackView = UIStackView(arrangedSubviews: [actionStackView, title])
        stackView.axis = .vertical
        stackView.alignment = .leading
        stackView.spacing = 4
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)
        NSLayoutConstraint.activate([
            artwork.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            artwork.topAnchor.constraint(equalTo: topAnchor, constant: artworkFrame.minY),
            artwork.widthAnchor.constraint(equalToConstant: artworkFrame.width),
            artwork.heightAnchor.constraint(equalToConstant: artworkFrame.height),
            stackView.leadingAnchor.constraint(equalTo: artwork.trailingAnchor, constant: 10),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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
