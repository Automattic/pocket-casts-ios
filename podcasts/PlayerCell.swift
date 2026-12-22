import PocketCastsDataModel
import UIKit

class PlayerCell: ThemeableListCell {
    override var themeOverride: Theme.ThemeType? {
        didSet {
            super.updateColor()
            episodeTitle.themeOverride = themeOverride
            episodeInfo.themeOverride = themeOverride
            dayName.themeOverride = themeOverride
            dividerView.themeOverride = themeOverride
            starIndicator?.image = PlayerCell.starIndicatorImage(for: themeOverride ?? Theme.shared.activeTheme)
        }
    }

    @IBOutlet var podcastImage: PodcastImageView!
    @IBOutlet var episodeTitle: ThemeableLabel! {
        didSet {
            episodeTitle.style = .primaryText01
            episodeTitle.font = UIFont.font(ofSize: 15, weight: .medium, scalingWith: .subheadline)
        }
    }

    @IBOutlet var episodeInfo: ThemeableLabel! {
        didSet {
            episodeInfo.style = .primaryText02
            episodeInfo.font = UIFont.font(ofSize: 13, scalingWith: .footnote)
        }
    }

    @IBOutlet var downloadedIndicator: UIImageView!

    @IBOutlet var starIndicator: UIImageView! {
        didSet {
            starIndicator.image = PlayerCell.starIndicatorImage(for: themeOverride ?? Theme.shared.activeTheme)
        }
    }

    private static var starIndicatorImageCache: [Theme.ThemeType: UIImage] = [:]

    private static func starIndicatorImage(for theme: Theme.ThemeType) -> UIImage? {
        if let cached = starIndicatorImageCache[theme] {
            return cached
        }
        let image = UIImage(named: "list_starred")?.tintedImage(ThemeColor.support10(for: theme))
        starIndicatorImageCache[theme] = image
        return image
    }

    @IBOutlet var dayName: ThemeableLabel! {
        didSet {
            dayName.style = .primaryText02
            dayName.font = UIFont.font(ofSize: 11, weight: .semibold, scalingWith: .caption2)
        }
    }

    @IBOutlet var downloadingIndicator: UIActivityIndicatorView! {
        didSet {
            downloadingIndicator.transform = CGAffineTransform(scaleX: 0.75, y: 0.75)
        }
    }

    @IBOutlet var selectView: UIView! {
        didSet {
            selectView.layer.borderWidth = 0
            selectView.layer.cornerRadius = 12
        }
    }

    private let dividerView: ThemeableView = {
        let view = ThemeableView()
        view.style = .primaryUi05
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    @IBOutlet var podcastImageToSelectViewConstraint: NSLayoutConstraint!
    @IBOutlet var selectViewLeadingConstraint: NSLayoutConstraint!
    @IBOutlet var selectTickImageView: UIImageView!

    var showTick = false {
        didSet {
            selectTickImageView.layer.removeAllAnimations()
            selectTickImageView.transform = .identity
            selectTickImageView.isHidden = !showTick
            selectView.backgroundColor = showTick ? AppTheme.colorForStyle(.primaryInteractive01, themeOverride: themeOverride) : AppTheme.colorForStyle(.primaryUi04, themeOverride: themeOverride)
            selectView.layer.borderWidth = showTick ? 0 : 2
            selectTickImageView.backgroundColor = AppTheme.colorForStyle(.primaryInteractive01, themeOverride: themeOverride)
            selectTickImageView.tintColor = AppTheme.colorForStyle(.primaryInteractive02, themeOverride: themeOverride)

            selectView.accessibilityLabel = showTick ? L10n.accessibilityDeselectEpisode : L10n.accessibilitySelectEpisode
        }
    }

    func setShowTick(_ showTick: Bool, animated: Bool) {
        guard animated, showTick != self.showTick else {
            self.showTick = showTick
            return
        }
        animateCheckmark(selectView, ring: selectView, fill: selectTickImageView, isChecked: showTick) {
            self.showTick = showTick
        }
    }

    private var episode: BaseEpisode?

    /// Added to the actions the list provides, such as the swipe actions.
    var playNowAccessibilityAction: UIAccessibilityCustomAction?

    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get {
            guard let playNowAccessibilityAction else { return super.accessibilityCustomActions }
            return [playNowAccessibilityAction] + (super.accessibilityCustomActions ?? [])
        }
        set {
            super.accessibilityCustomActions = newValue
        }
    }

    private var isBeingReordered = false {
        didSet {
            guard oldValue != isBeingReordered else { return }
            layer.shadowOpacity = isBeingReordered ? 0.25 : 0
            NotificationCenter.default.post(name: isBeingReordered ? .upNextReorderWillBegin : .upNextReorderDidEnd, object: nil)
        }
    }

    override func contentDidLoad() {
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: PlayerCell, _) in
            view.updateSize()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(updateCellForDownloadProgressChange), name: Constants.Notifications.downloadProgress, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateCellForDownloadStatusChange(_:)), name: Constants.Notifications.episodeDownloaded, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateCellForDownloadStatusChange(_:)), name: Constants.Notifications.episodeDownloadStatusChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateCellForBulkEpisodeChange), name: Constants.Notifications.manyEpisodesChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateCellForStarredChange(_:)), name: Constants.Notifications.episodeStarredChanged, object: nil)

        accessories = [.reorder(displayed: .always)]
        layer.shadowOffset = .zero
        layer.shadowRadius = 5
        setupDivider()
        updateSize()
    }

    private func setupDivider() {
        addSubview(dividerView)
        let heightConstraint = dividerView.heightAnchor.constraint(equalToConstant: 1)
        applyHairlineWidth(to: heightConstraint)
        NSLayoutConstraint.activate([
            dividerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dividerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dividerView.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightConstraint
        ])
    }

    /// Fades the whole cell, including its shadow. This uses a mask because the list controls the cell's alpha while it's being dragged.
    func setFadedOut(_ isFadedOut: Bool, animated: Bool = true) {
        if !isFadedOut, !animated {
            layer.mask = nil
            return
        }
        guard isFadedOut || layer.mask != nil else { return }

        let mask = layer.mask ?? {
            let mask = CALayer()
            mask.backgroundColor = UIColor.black.cgColor
            mask.frame = bounds.insetBy(dx: -20, dy: -20)
            layer.mask = mask
            return mask
        }()

        let fade = CABasicAnimation(keyPath: #keyPath(CALayer.opacity))
        fade.fromValue = mask.presentation()?.opacity ?? mask.opacity
        fade.toValue = isFadedOut ? 0 : 1
        fade.duration = 0.15

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self, weak mask] in
            // Unless it was faded out again in the meantime.
            guard let self, let mask, layer.mask === mask, mask.opacity == 1 else { return }
            layer.mask = nil
        }
        mask.opacity = isFadedOut ? 0 : 1
        mask.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)

        isBeingReordered = state.isReordering
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func populateFrom(episode: BaseEpisode) {
        self.episode = episode

        episodeTitle.text = episode.displayableTitle()
        if let episode = episode as? Episode {
            podcastImage.setPodcast(uuid: episode.podcastUuid, size: .list)
        } else if let episode = episode as? UserEpisode {
            podcastImage.setUserEpisode(uuid: episode.uuid, size: .list)
        }
        updateDownloadStatus()
        updateStarStatus()

        EpisodeDateHelper.setDate(episode: episode, on: dayName, tintColor: ThemeColor.primaryText01(for: themeOverride))
        accessibilityLabel = labelForAccessibility(episode: episode)
    }

    private func updateStarStatus() {
        starIndicator.isHidden = !(episode?.keepEpisode ?? false)
    }

    private func labelForAccessibility(episode: BaseEpisode?) -> String {
        guard let episode else { return "" }
        let heading = dayName.text?.replacingOccurrences(of: "•", with: ",") ?? ""
        let title = episodeTitle.text ?? ""
        let subtitle = episode.subTitle()
        let info = episodeInfo.text ?? ""

        var desc = [heading, subtitle, title, info]
        if episode.keepEpisode {
            desc.append(L10n.statusStarred)
        }
        if episode.downloaded(pathFinder: DownloadManager.shared) {
            desc.append(L10n.statusDownloaded)
        } else if let playbackError = episode.playbackErrorDetails {
            desc.append(playbackError)
        }

        return desc.joined(separator: ". ")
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

    /// Bulk changes, like removing the downloads of several episodes, don't say which episodes changed
    @objc private func updateCellForBulkEpisodeChange() {
        guard let ourEpisode = episode, let updatedEpisode = DataManager.shared.findBaseEpisode(uuid: ourEpisode.uuid) else { return }

        episode = updatedEpisode

        updateDownloadStatus()
    }

    @objc private func updateCellForStarredChange(_ notification: Notification) {
        // make sure this event is related to our episode
        guard let ourEpisode = episode, let uuid = notification.object as? String, ourEpisode.uuid == uuid else { return }

        // reload our episode so we get the latest starred status for it
        episode = DataManager.shared.findBaseEpisode(uuid: ourEpisode.uuid)

        updateStarStatus()
    }

    func updateDownloadStatus() {
        guard let episode else {
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = true
            return
        }

        if let episode = episode as? UserEpisode, episode.uploadStatus == UploadStatus.missing.rawValue {
            episodeInfo.text = L10n.downloadErrorNotUploaded
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = true

            return
        }

        if episode.queued() {
            downloadingIndicator.stopAnimating()
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = true
            episodeInfo.text = episode.displayableInfo(includeSize: Settings.primaryRowAction == .download)
        } else if episode.downloading() {
            if !downloadingIndicator.isAnimating {
                downloadingIndicator.startAnimating()
                downloadingIndicator.isHidden = false
                downloadedIndicator.isHidden = true
            }
            episodeInfo.text = episode.displayableInfo(includeSize: Settings.primaryRowAction == .download)
        } else if episode.downloaded(pathFinder: DownloadManager.shared) {
            downloadingIndicator.stopAnimating()
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = false
            episodeInfo.text = episode.displayableTimeLeft()
        } else {
            downloadingIndicator.isHidden = true
            downloadedIndicator.isHidden = true
            episodeInfo.text = episode.displayableTimeLeft()
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        layer.mask = nil

        showTick = false
    }

    private var isShowingSelect = false

    func shouldShowSelect(show: Bool, animate: Bool) {
        isShowingSelect = show
        if animate {
            if show {
                selectView.layer.borderWidth = 2
            }
            contentView.layoutIfNeeded()
            UIView.animate(withDuration: Constants.Animation.defaultAnimationTime, animations: {
                self.selectViewLeadingConstraint.constant = show ? 16 : -24
                self.contentView.layoutIfNeeded()
            }, completion: { _ in
                if !show {
                    self.showTick = false
                    self.selectView.layer.borderWidth = 0
                }
            })
        } else {
            selectViewLeadingConstraint.constant = show ? 16 : -24
            showTick = false
            selectView.layer.borderWidth = show ? 2 : 0
        }
    }

    override func handleThemeDidChange() {
        selectView.layer.borderColor = AppTheme.colorForStyle(.primaryIcon02, themeOverride: themeOverride).cgColor
        selectView.backgroundColor = showTick ? AppTheme.colorForStyle(.primaryInteractive01, themeOverride: themeOverride) : AppTheme.colorForStyle(.primaryUi04, themeOverride: themeOverride)
        selectView.layer.borderWidth = showTick ? 0 : 2
        selectTickImageView.backgroundColor = AppTheme.colorForStyle(.primaryInteractive01, themeOverride: themeOverride)
        selectTickImageView.tintColor = AppTheme.colorForStyle(.primaryInteractive02, themeOverride: themeOverride)
        downloadingIndicator.color = AppTheme.colorForStyle(.primaryIcon01, themeOverride: themeOverride)
        // Update the reorder control color
        let activeTheme = themeOverride ?? Theme.shared.activeTheme
        starIndicator.image = PlayerCell.starIndicatorImage(for: activeTheme)
        overrideUserInterfaceStyle = activeTheme.isDark ? .dark : .light
    }

    private func updateSize() {
        let metric = UIFontMetrics(forTextStyle: .largeTitle)
        let imageSize = max(56, metric.scaledValue(for: 56))
        podcastImage.updateSizeConstraints(to: imageSize)

        let iconSize = max(16, metric.scaledValue(for: 16))
        downloadedIndicator.updateSizeConstraints(to: iconSize)
        downloadingIndicator.updateSizeConstraints(to: iconSize)
        starIndicator.updateSizeConstraints(to: iconSize)

        let tickSize = max(24, metric.scaledValue(for: 24))
        selectTickImageView.updateSizeConstraints(to: tickSize)
        selectTickImageView.layer.cornerRadius = tickSize / 2

        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        episodeTitle.numberOfLines = isAccessibilitySize ? 3 : 2
        dayName.numberOfLines = isAccessibilitySize ? 2 : 1
        invalidateIntrinsicContentSize()
    }
}

extension PlayerCell: MultiSelectCheckmarkCell {
    var multiSelectCheckmark: UIView? {
        isShowingSelect ? selectView : nil
    }
}
