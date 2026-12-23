import PocketCastsDataModel
import UIKit

/// Morphs the dragged episode into a raised card while it's held over the now playing row, to say that letting go plays it.
///
/// The now playing row is pushed out underneath. The card then either turns back into the dragged row, or settles into
/// the now playing row.
class UpNextDragToPlayOverlayView: UIView {
    private enum Metrics {
        /// How much bigger the card is than the now playing row, on each side.
        static let cardOutset = CGSize(width: 4, height: 8)
        static let cardPadding: CGFloat = 8
        static let artworkLeading: CGFloat = 12
        static let textSpacing: CGFloat = 12
        static let labelSpacing: CGFloat = 4
        static let artworkScale: CGFloat = 1.4
        static let pushDistance: CGFloat = 48
        static let pushedScale: CGFloat = 0.85
        static let shadowOpacity: Float = 0.25
    }

    private enum Phase {
        case raised, returning, settling
    }

    private let backgroundView = UIView()
    private let artworkView = UIImageView()
    private let scrimView = UIView()
    private let playIcon = UIImageView()
    private let releaseLabel = UILabel()
    private let titleLabel = UILabel()

    private weak var draggedCell: PlayerCell?
    private weak var pushedCell: UpNextNowPlayingCell?
    /// The now playing row to settle into, which can change if the list reloads in the meantime.
    private var settlingCell: () -> UpNextNowPlayingCell? = { nil }

    private var phase = Phase.raised
    private let isReduceMotionEnabled = UIAccessibility.isReduceMotionEnabled

    /// 0 is the row that the card comes from or goes to, and 1 is the raised card.
    private var progress: CGFloat = 0
    private var animation: Animation?
    private var displayLink: CADisplayLink?

    // Where the views are in the raised card
    private var artworkFrame = CGRect.zero
    private var titleFrame = CGRect.zero
    private var releaseFrame = CGRect.zero

    init(episode: BaseEpisode, themeOverride: Theme.ThemeType?) {
        super.init(frame: .zero)

        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        // Above the dragged cell, which would otherwise cover the row.
        layer.zPosition = 10_000

        // The same background as the now playing card, on top of an opaque color as some themes' card is translucent.
        let activeTheme = themeOverride ?? Theme.shared.activeTheme
        let backgroundStyle: ThemeStyle = activeTheme == .rosé ? .primaryUi02Active : .primaryField01
        backgroundView.backgroundColor = AppTheme.colorForStyle(.primaryUi02, themeOverride: themeOverride)
        backgroundView.layer.cornerRadius = 12
        backgroundView.layer.shadowOffset = CGSize(width: 0, height: 4)
        backgroundView.layer.shadowRadius = 12
        backgroundView.layer.shadowOpacity = Metrics.shadowOpacity
        let tintView = UIView()
        tintView.backgroundColor = AppTheme.colorForStyle(backgroundStyle, themeOverride: themeOverride)
        tintView.layer.cornerRadius = 12
        tintView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backgroundView.addSubview(tintView)

        artworkView.contentMode = .scaleAspectFill
        artworkView.clipsToBounds = true
        artworkView.layer.cornerRadius = 4
        scrimView.backgroundColor = .black.withAlphaComponent(0.5)
        scrimView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        playIcon.image = UIImage(systemName: "play.fill")
        playIcon.tintColor = .white
        playIcon.contentMode = .scaleAspectFit
        artworkView.addSubview(scrimView)
        artworkView.addSubview(playIcon)

        releaseLabel.text = L10n.upNextDragToPlayRelease
        releaseLabel.font = UIFont.font(ofSize: 13, weight: .semibold, scalingWith: .footnote)
        releaseLabel.textColor = AppTheme.colorForStyle(.primaryText02, themeOverride: themeOverride)
        releaseLabel.adjustsFontSizeToFitWidth = true
        releaseLabel.minimumScaleFactor = 0.5

        titleLabel.text = episode.displayableTitle()
        titleLabel.font = UIFont.font(ofSize: 15, weight: .medium, scalingWith: .subheadline)
        titleLabel.textColor = AppTheme.colorForStyle(.primaryText01, themeOverride: themeOverride)

        [backgroundView, artworkView, releaseLabel, titleLabel].forEach(addSubview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopAnimating()
        }
    }

    // MARK: - Showing and Hiding

    func show(in list: UICollectionView, from draggedCell: PlayerCell, over nowPlayingCell: UpNextNowPlayingCell) {
        self.draggedCell = draggedCell
        pushedCell = nowPlayingCell
        // Already loaded in the row, so it doesn't flash a placeholder.
        artworkView.image = draggedCell.podcastImage.imageView?.image

        let rowFrame = Self.untransformedFrame(of: nowPlayingCell.roundedBackgroundView, in: list)
        frame = rowFrame.insetBy(dx: -Metrics.cardOutset.width, dy: -Metrics.cardOutset.height)
        list.addSubview(self)
        let visibleRow = list.bounds.inset(by: list.adjustedContentInset).intersection(rowFrame)
        layoutCard(artworkSize: nowPlayingCell.podcastImage.bounds.width * Metrics.artworkScale,
                   centerY: visibleRow.isNull ? bounds.midY : convert(visibleRow, from: list).midY)
        raise()
    }

    /// Raises the card again if it was on its way back to the same row. Returns whether it did.
    func showAgain(from draggedCell: PlayerCell, over nowPlayingCell: UpNextNowPlayingCell) -> Bool {
        guard superview != nil, phase != .settling, self.draggedCell === draggedCell, pushedCell === nowPlayingCell else { return false }

        raise()
        return true
    }

    private func raise() {
        phase = .raised
        animate(to: 1, duration: 0.4, curve: isReduceMotionEnabled ? .decelerate : .overshoot)
    }

    /// Turns the card back into the dragged row, wherever that is by now.
    func hide() {
        guard phase == .raised else { return }

        phase = .returning
        animate(to: 0, duration: 0.22, curve: .decelerate)
    }

    /// Lands the card on the now playing row, which now shows the dropped episode.
    func settle(into nowPlayingCell: @escaping () -> UpNextNowPlayingCell?) {
        restoreCells()
        guard superview != nil, let cell = nowPlayingCell() else {
            finish()
            return
        }

        phase = .settling
        settlingCell = nowPlayingCell
        // Truncated like the row's title, so that they match when the row takes over.
        titleLabel.numberOfLines = cell.episodeTitle.numberOfLines
        titleFrame.origin.x = isRightToLeft ? titleFrame.maxX - cell.episodeTitle.bounds.width : titleFrame.minX
        titleFrame.size = cell.episodeTitle.bounds.size
        animate(to: 0, duration: 0.3, curve: .easeInOut)
    }

    /// Removes the card right away, unless it's settling, which carries on when the list reloads.
    func cancel() {
        guard phase != .settling else { return }
        finish()
    }

    private func finish() {
        stopAnimating()
        restoreCells()
        settlingCell()?.resetDragToPlayAppearance()
        removeFromSuperview()
    }

    private func restoreCells() {
        draggedCell?.isMaskedOut = false
        pushedCell?.resetDragToPlayAppearance()
        draggedCell = nil
        pushedCell = nil
    }

    // MARK: - Layout

    private var isRightToLeft: Bool {
        effectiveUserInterfaceLayoutDirection == .rightToLeft
    }

    /// - Parameter centerY: The middle of the part of the row that isn't scrolled under the bars, so the cue can be read.
    private func layoutCard(artworkSize: CGFloat, centerY: CGFloat) {
        let artworkSize = min(artworkSize, bounds.height - 2 * Metrics.cardPadding)
        let releaseHeight = releaseLabel.intrinsicContentSize.height
        let titleHeight = titleLabel.intrinsicContentSize.height
        let textHeight = releaseHeight + Metrics.labelSpacing + titleHeight

        let margin = min(max(artworkSize, textHeight) / 2 + Metrics.cardPadding, bounds.midY)
        let centerY = min(max(centerY, margin), bounds.height - margin)
        artworkFrame = CGRect(x: Metrics.artworkLeading, y: centerY - artworkSize / 2, width: artworkSize, height: artworkSize)

        let textX = artworkFrame.maxX + Metrics.textSpacing
        let textWidth = bounds.width - textX - Metrics.artworkLeading
        releaseFrame = CGRect(x: textX, y: centerY - textHeight / 2, width: textWidth, height: releaseHeight)
        titleFrame = CGRect(x: textX, y: releaseFrame.maxY + Metrics.labelSpacing, width: textWidth, height: titleHeight)

        if isRightToLeft {
            artworkFrame.origin.x = bounds.width - artworkFrame.maxX
            releaseFrame.origin.x = bounds.width - releaseFrame.maxX
            titleFrame.origin.x = bounds.width - titleFrame.maxX
        }
    }

    /// The frame of a view as if it had no transform, as the now playing row is pushed out with one.
    static func untransformedFrame(of view: UIView, in ancestor: UIView) -> CGRect {
        let size = view.bounds.size
        let frame = CGRect(x: view.center.x - size.width / 2, y: view.center.y - size.height / 2, width: size.width, height: size.height)
        return view.superview?.convert(frame, to: ancestor) ?? frame
    }

    // MARK: - Animation

    /// This runs its own animation as the dragged row that the card comes from and goes to moves in the meantime.
    private struct Animation {
        enum Curve {
            case overshoot, decelerate, easeInOut

            func value(at time: CGFloat) -> CGFloat {
                let remaining = 1 - time
                switch self {
                case .overshoot:
                    let tension: CGFloat = 1.6
                    return 1 + remaining * remaining * (tension - (tension + 1) * remaining)
                case .decelerate:
                    return 1 - remaining * remaining
                case .easeInOut:
                    return time * time * (3 - 2 * time)
                }
            }
        }

        let start: CGFloat
        let end: CGFloat
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let curve: Curve
    }

    private func animate(to end: CGFloat, duration: CFTimeInterval, curve: Animation.Curve) {
        animation = Animation(start: progress, end: end, startTime: CACurrentMediaTime(), duration: duration, curve: curve)
        if displayLink == nil {
            // Retains the view, until the animation ends or the view leaves the window.
            let displayLink = CADisplayLink(target: self, selector: #selector(step))
            displayLink.add(to: .main, forMode: .common)
            self.displayLink = displayLink
        }
        update()
    }

    private func stopAnimating() {
        displayLink?.invalidate()
        displayLink = nil
        animation = nil
    }

    @objc private func step(_ displayLink: CADisplayLink) {
        guard let animation else { return }

        let time = min(max((displayLink.targetTimestamp - animation.startTime) / animation.duration, 0), 1)
        progress = animation.start + (animation.end - animation.start) * animation.curve.value(at: time)
        update()

        guard time >= 1 else { return }
        if phase == .raised {
            stopAnimating()
        } else {
            finish()
        }
    }

    private struct Origin {
        let background: CGRect
        let artwork: CGRect
        let title: CGRect
    }

    /// Where the views are in the row that the card comes from or goes to.
    private func origin() -> Origin? {
        if phase == .settling {
            guard let cell = settlingCell() else { return nil }
            return Origin(background: cell.roundedBackgroundView.convert(cell.roundedBackgroundView.bounds, to: self),
                          artwork: cell.podcastImage.convert(cell.podcastImage.bounds, to: self),
                          title: cell.episodeTitle.convert(cell.episodeTitle.bounds, to: self))
        }

        guard let cell = draggedCell, let superview else { return nil }
        // Where it is on screen, as the list animates it back into the queue.
        let cellFrame = convert((cell.layer.presentation() ?? cell.layer).frame, from: superview)
        func frame(of view: UIView) -> CGRect {
            view.convert(view.bounds, to: cell).offsetBy(dx: cellFrame.minX, dy: cellFrame.minY)
        }
        return Origin(background: cellFrame, artwork: frame(of: cell.podcastImage), title: frame(of: cell.episodeTitle))
    }

    private func update() {
        // Nil for a moment if the list reloads while the card is settling.
        guard let origin = origin() else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let isSettling = phase == .settling
        // With Reduce Motion, the card fades in and out in place.
        let movement = isReduceMotionEnabled ? 1 : progress

        backgroundView.frame = lerp(origin.background, bounds, movement)
        backgroundView.layer.shadowPath = UIBezierPath(roundedRect: backgroundView.bounds, cornerRadius: 12).cgPath
        artworkView.frame = lerp(origin.artwork, artworkFrame, movement)
        let originTitleX = isRightToLeft ? origin.title.maxX - titleFrame.width : origin.title.minX
        titleLabel.frame = CGRect(origin: CGPoint(x: lerp(originTitleX, titleFrame.minX, movement), y: lerp(origin.title.minY, titleFrame.minY, movement)),
                                  size: titleFrame.size)

        // Swaps with the dragged row while they're nearly in the same place.
        let visibility = fraction(progress, from: 0, to: isSettling || isReduceMotionEnabled ? 1 : 0.1)
        let contentVisibility = isSettling && !isReduceMotionEnabled ? 1 : visibility
        backgroundView.alpha = visibility
        artworkView.alpha = contentVisibility
        titleLabel.alpha = contentVisibility

        let cue = fraction(progress, from: 0.5, to: 1)
        releaseLabel.frame = releaseFrame.offsetBy(dx: 0, dy: isReduceMotionEnabled ? 0 : -releaseFrame.height * (1 - cue) / 2)
        releaseLabel.alpha = cue
        scrimView.alpha = cue
        playIcon.alpha = cue
        let iconSize = artworkFrame.width * 0.4 * movement
        playIcon.frame = CGRect(x: (artworkView.bounds.width - iconSize) / 2, y: (artworkView.bounds.height - iconSize) / 2, width: iconSize, height: iconSize)

        if isSettling {
            // The card's own title lands in its place.
            settlingCell()?.episodeTitle.alpha = isReduceMotionEnabled ? 1 : 0
        } else {
            // Stays under the card until that's opaque, so the now playing row doesn't show through both.
            draggedCell?.isMaskedOut = visibility >= 1
            if let pushedView = pushedCell?.roundedBackgroundView {
                let scale = lerp(1, Metrics.pushedScale, movement)
                pushedView.alpha = 1 - fraction(progress, from: 0.3, to: 1)
                pushedView.transform = isReduceMotionEnabled ? .identity : CGAffineTransform(translationX: 0, y: Metrics.pushDistance * movement).scaledBy(x: scale, y: scale)
            }
        }
    }

    private func lerp(_ start: CGFloat, _ end: CGFloat, _ fraction: CGFloat) -> CGFloat {
        start + (end - start) * fraction
    }

    private func lerp(_ start: CGRect, _ end: CGRect, _ fraction: CGFloat) -> CGRect {
        CGRect(x: lerp(start.minX, end.minX, fraction),
               y: lerp(start.minY, end.minY, fraction),
               width: lerp(start.width, end.width, fraction),
               height: lerp(start.height, end.height, fraction))
    }

    private func fraction(_ value: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
        min(max((value - start) / (end - start), 0), 1)
    }
}
