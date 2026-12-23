import PocketCastsDataModel
import PocketCastsUtils
import UIKit

class UpNextNowPlayingCell: ThemeableListCell {
    override var themeOverride: Theme.ThemeType? {
        didSet {
            super.updateColor()
            episodeTitle.themeOverride = themeOverride
            dateLabel.themeOverride = themeOverride
            timeRemainingLabel.themeOverride = themeOverride
            roundedBackgroundView.themeOverride = themeOverride
        }
    }

    @IBOutlet var roundedBackgroundView: ThemeableView!

    @IBOutlet var progressView: UIView!

    @IBOutlet var podcastImage: PodcastImageView!
    @IBOutlet var dateLabel: ThemeableLabel! {
        didSet {
            dateLabel.style = .primaryText02
            dateLabel.font = UIFont.font(ofSize: 12, weight: .semibold, scalingWith: .caption1)
            dateLabel.adjustsFontForContentSizeCategory = true
        }
    }

    @IBOutlet var downloadedIndicator: UIImageView!
    @IBOutlet var downloadingIndicator: UIActivityIndicatorView! {
        didSet {
            downloadingIndicator.transform = CGAffineTransform(scaleX: 0.75, y: 0.75)
        }
    }

    @IBOutlet var timeRemainingLabel: ThemeableLabel! {
        didSet {
            timeRemainingLabel.style = .primaryText02
            timeRemainingLabel.font = UIFont.font(ofSize: 13, scalingWith: .footnote)
            timeRemainingLabel.adjustsFontForContentSizeCategory = true
        }
    }

    @IBOutlet var episodeTitle: ThemeableLabel! {
        didSet {
            episodeTitle.style = .primaryText01
            episodeTitle.font = UIFont.font(ofSize: 15, weight: .medium, scalingWith: .subheadline)
            episodeTitle.adjustsFontForContentSizeCategory = true
        }
    }

    @IBOutlet var disclosureImageView: UIImageView!

    @IBOutlet var playingAnimationView: NowPlayingAnimationView!

    @IBOutlet var progressViewWidthConstraint: NSLayoutConstraint!

    @IBOutlet private var dateLeadingToArtworkConstraint: NSLayoutConstraint!
    @IBOutlet private var dateTopToBackgroundConstraint: NSLayoutConstraint!
    @IBOutlet private var artworkCenterYConstraint: NSLayoutConstraint!
    @IBOutlet private var animationLeadingToTitleConstraint: NSLayoutConstraint!
    @IBOutlet private var disclosureCenterYConstraint: NSLayoutConstraint!

    private lazy var stackedConstraints: [NSLayoutConstraint] = [
        dateLabel.leadingAnchor.constraint(equalTo: roundedBackgroundView.leadingAnchor, constant: 12),
        dateLabel.trailingAnchor.constraint(equalTo: roundedBackgroundView.trailingAnchor, constant: -12),
        dateLabel.topAnchor.constraint(equalTo: podcastImage.bottomAnchor, constant: 8),
        podcastImage.topAnchor.constraint(equalTo: roundedBackgroundView.topAnchor, constant: 10),
        disclosureImageView.centerYAnchor.constraint(equalTo: podcastImage.centerYAnchor)
    ]

    private lazy var sideBySideConstraints: [NSLayoutConstraint] = [
        dateLeadingToArtworkConstraint,
        dateTopToBackgroundConstraint,
        artworkCenterYConstraint,
        animationLeadingToTitleConstraint,
        disclosureCenterYConstraint
    ]

    private var episode: BaseEpisode? = nil
    private var progressWidthReference: CGFloat = 0

    override func contentDidLoad() {
        style = .primaryUi02

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: UpNextNowPlayingCell, _) in
            view.updateSize()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(progressUpdated), name: Constants.Notifications.playbackProgress, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(progressUpdated), name: Constants.Notifications.chapterSelectionChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updatePlayingAnimation), name: Constants.Notifications.playbackPaused, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updatePlayingAnimation), name: Constants.Notifications.playbackStarted, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateCellForDownloadProgressChange), name: Constants.Notifications.downloadProgress, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateCellForDownloadStatusChange(_:)), name: Constants.Notifications.episodeDownloaded, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateCellForDownloadStatusChange(_:)), name: Constants.Notifications.episodeDownloadStatusChanged, object: nil)

        updateSize()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func populateFrom(episode: BaseEpisode) {
        self.episode = DataManager.shared.findBaseEpisode(uuid: episode.uuid) // this is a bit hacky, but we're likely to be passed the cached version here from the player, so reload it from the database to get the latest version with the correct download stats

        episodeTitle.text = episode.displayableTitle()

        if let episode = episode as? Episode {
            podcastImage.setPodcast(uuid: episode.podcastUuid, size: .list)
        } else if let episode = episode as? UserEpisode {
            podcastImage.setUserEpisode(uuid: episode.uuid, size: .list)
        }

        EpisodeDateHelper.setDate(episode: episode, on: dateLabel, tintColor: ThemeColor.primaryText02(for: themeOverride))

        if let dateText = dateLabel.text {
            dateLabel.accessibilityLabel = L10n.queueNowPlayingAccessibility(dateText)
        }
        progressUpdated(animated: false)
        updateDownloadStatus()
    }

    @objc func progressUpdated(animated: Bool = true) {
        layoutIfNeeded()

        let duration: Double
        let currentTime: TimeInterval

        if let episode {
            duration = episode.duration
            currentTime = PlaybackManager.shared.currentTime
        }
        else {
            duration = 1
            currentTime = 1
        }

        guard duration > 0, currentTime.isFinite else { return }

        let remaining = max(0, duration - currentTime - PlaybackManager.shared.deselectedChapterDuration(after: currentTime))
        timeRemainingLabel.text = L10n.queueTimeRemaining(TimeFormatter.shared.multipleUnitFormattedShortTime(time: remaining))

        let percentageLapsed = CGFloat(currentTime / duration)
        progressWidthReference = roundedBackgroundView.bounds.width
        progressViewWidthConstraint.constant = percentageLapsed * progressWidthReference

        playingAnimationView.animating = PlaybackManager.shared.isPlaying

        updateDownloadStatus()

        if animated {
            UIView.animate(withDuration: 0.95) {
                self.layoutIfNeeded()
            }
        } else { layoutIfNeeded() }
    }

    @objc func updatePlayingAnimation() {
        playingAnimationView.animating = PlaybackManager.shared.isPlaying
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        contentView.layoutIfNeeded()

        if progressWidthReference != roundedBackgroundView.bounds.width {
            progressUpdated(animated: false)
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        progressWidthReference = 0
        progressViewWidthConstraint.constant = 0
        playingAnimationView.animating = false
        resetDragToPlayAppearance()
    }

    /// Undoes what `UpNextDragToPlayOverlayView` changes while an episode is held over the cell.
    func resetDragToPlayAppearance() {
        roundedBackgroundView.transform = .identity
        roundedBackgroundView.alpha = 1
        episodeTitle.alpha = 1
    }

    override func handleThemeDidChange() {
        super.handleThemeDidChange()

        let activeTheme = themeOverride ?? Theme.shared.activeTheme

        roundedBackgroundView.style = activeTheme == .rosé ? .primaryUi02Active : .primaryField01

        // Progress view
        if activeTheme == .rosé {
            progressView.backgroundColor = AppTheme.colorForStyle(.primaryIcon02Selected, themeOverride: themeOverride).withAlphaComponent(0.1)
        } else if activeTheme.isDark {
            progressView.backgroundColor = AppTheme.colorForStyle(.playerContrast06, themeOverride: themeOverride).withAlphaComponent(0.1)
        } else {
            progressView.backgroundColor = .black.withAlphaComponent(0.1)
        }

        // Disclosure icon
        switch activeTheme {
        case .dark:
            disclosureImageView.backgroundColor = AppTheme.colorForStyle(.primaryInteractive02)
            disclosureImageView.tintColor = nil

        case .contrastLight, .contrastDark:
            disclosureImageView.backgroundColor = AppTheme.colorForStyle(.primaryInteractive01, themeOverride: themeOverride)
            disclosureImageView.tintColor = AppTheme.colorForStyle(.primaryInteractive02, themeOverride: themeOverride)

        default:
            disclosureImageView.backgroundColor = AppTheme.colorForStyle(.primaryUi05, themeOverride: themeOverride)
            disclosureImageView.tintColor = AppTheme.colorForStyle(.primaryInteractive01, themeOverride: themeOverride)
        }
        downloadingIndicator.color = AppTheme.colorForStyle(.primaryIcon01, themeOverride: themeOverride)
        playingAnimationView.setFillColor(AppTheme.colorForStyle(.primaryText01, themeOverride: themeOverride))
    }

    func updateDownloadStatus() {
        defer {
            setNeedsUpdateConstraints()
        }
        guard let episode else {
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = true
            return
        }
        if let episode = episode as? UserEpisode, episode.uploadStatus == UploadStatus.missing.rawValue {
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = true

            return
        }

        if episode.queued() {
            downloadingIndicator.stopAnimating()
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = true
        } else if episode.downloading() {
            if !downloadingIndicator.isAnimating {
                downloadingIndicator.startAnimating()
                downloadingIndicator.isHidden = false
                downloadedIndicator.isHidden = true
            }
        } else if episode.downloaded(pathFinder: DownloadManager.shared) {
            downloadingIndicator.stopAnimating()
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = false
        } else {
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = true
        }
    }

    @objc private func updateCellForDownloadProgressChange() {
        guard let ourEpisode = episode, let _ = DownloadManager.shared.progressManager.progress(forEpisodeUuid: ourEpisode.uuid) else { return }

        if !ourEpisode.downloading() {
            episode = DataManager.shared.findBaseEpisode(uuid: ourEpisode.uuid)
        }

        updateDownloadStatus()
    }

    @objc private func updateCellForDownloadStatusChange(_ notification: Notification) {
        // make sure this event is related to our episode
        guard let ourEpisode = episode, let uuid = notification.object as? String, ourEpisode.uuid == uuid else { return }

        // if it is, reload our episode so we get the latest status for it
        episode = DataManager.shared.findBaseEpisode(uuid: ourEpisode.uuid)

        updateDownloadStatus()
    }

    // MARK: - Dynamic Type Support

    private func updateSize() {
        let metric = UIFontMetrics(forTextStyle: .largeTitle)
        let imageSize = max(48, metric.scaledValue(for: 48))
        podcastImage.updateSizeConstraints(to: imageSize)

        let iconSize = max(16, metric.scaledValue(for: 16))
        downloadedIndicator.updateSizeConstraints(to: iconSize)
        downloadingIndicator.updateSizeConstraints(to: iconSize)

        let buttonSize = max(24, metric.scaledValue(for: 24))
        disclosureImageView.updateSizeConstraints(to: buttonSize)
        disclosureImageView.layer.cornerRadius = buttonSize / 2

        playingAnimationView.updateSizeConstraints(to: buttonSize)

        updateDownloadStatus()

        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        episodeTitle.numberOfLines = isAccessibilitySize ? 3 : 1
        dateLabel.numberOfLines = isAccessibilitySize ? 2 : 1

        updateLayout()
        invalidateIntrinsicContentSize()
    }

    private func updateLayout() {
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        guard stackedConstraints.first?.isActive != stacked else { return }

        if stacked {
            NSLayoutConstraint.deactivate(sideBySideConstraints)
            NSLayoutConstraint.activate(stackedConstraints)
        } else {
            NSLayoutConstraint.deactivate(stackedConstraints)
            NSLayoutConstraint.activate(sideBySideConstraints)
        }
    }
}
