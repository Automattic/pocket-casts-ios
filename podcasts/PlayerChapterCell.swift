import PocketCastsUtils
import PocketCastsDataModel
import UIKit

@MainActor
class PlayerChapterCell: UITableViewCell {
    @IBOutlet var chapterName: UILabel! {
        didSet {
            chapterName.font = .font(ofSize: 14, weight: .medium, scalingWith: .subheadline)
            chapterName.adjustsFontForContentSizeCategory = true
        }
    }
    @IBOutlet var chapterLength: UILabel! {
        didSet {
            chapterLength.font = .font(ofSize: 12, weight: .semibold, scalingWith: .caption1)
            chapterLength.adjustsFontForContentSizeCategory = true
        }
    }

    @IBOutlet var chapterNumber: UILabel! {
        didSet {
            chapterNumber.font = .font(ofSize: 12, weight: .semibold, scalingWith: .caption1)
            chapterNumber.adjustsFontForContentSizeCategory = true
        }
    }
    @IBOutlet var nowPlayingAnimation: NowPlayingAnimationView!
    @IBOutlet var linkAndTimeView: UIView! {
        didSet {
            let tap = UITapGestureRecognizer(target: self, action: #selector(linkTapped(_:)))
            linkAndTimeView.addGestureRecognizer(tap)
            linkAndTimeView.isUserInteractionEnabled = true
        }
    }

    @IBOutlet var linkView: UIView!
    @IBOutlet var seperatorView: UIView!
    @IBOutlet var progressViewWidth: NSLayoutConstraint!
    @IBOutlet var isPlayingView: UIView!
    @IBOutlet weak var toggleChapterButton: BouncyButton!
    @IBOutlet weak var chapterButtonWidth: NSLayoutConstraint!

    private var onLinkTapped: ((URL) -> Void)?
    private var chapter: ChapterInfo?

    enum ChapterPlayState { case played, currentlyPlaying, currentlyPaused, future }

    private var playState = ChapterPlayState.played

    private var isChapterToggleEnabled: Bool = false

    /// Shown in place of the chapter number while a fingerprint-based seek is being
    /// resolved for this row (generated chapters — see `ChaptersViewController`).
    private lazy var resolvingSpinner: UIActivityIndicatorView = {
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.hidesWhenStopped = true
        contentView.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: chapterNumber.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: chapterNumber.centerYAnchor)
        ])
        return spinner
    }()

    override func awakeFromNib() {
        super.awakeFromNib()

        MainActor.assumeIsolated {
            NotificationCenter.default.addObserver(self, selector: #selector(progressUpdated), name: Constants.Notifications.playbackProgress, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(progressUpdated), name: Constants.Notifications.podcastChaptersDidUpdate, object: nil)
            contentView.backgroundColor = UIColor.clear
            backgroundColor = UIColor.clear
        }
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        setSelectedState(selected: selected)
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        setSelectedState(selected: highlighted)
    }

    private func setSelectedState(selected: Bool) {
        switch playState {
        case .currentlyPlaying, .currentlyPaused:
            isPlayingView.backgroundColor = selected ? ThemeColor.playerContrast05() : ThemeColor.playerContrast06()
        case .played, .future:
            backgroundColor = selected ? ThemeColor.playerContrast05() : UIColor.clear
        }
    }

    func populateFrom(chapter: ChapterInfo, playState: ChapterPlayState, isChapterToggleEnabled: Bool, linkTapped: @escaping ((URL) -> Void)) {
        self.playState = playState
        self.isChapterToggleEnabled = isChapterToggleEnabled
        chapterName.text = chapter.title
        chapterLength.text = TimeFormatter.shared.singleUnitFormattedShortestTime(time: chapter.duration)
        chapterNumber.text = "\(chapter.index + 1)"
        linkView.isHidden = (chapter.url == nil || isChapterToggleEnabled)

        nowPlayingAnimation.animating = false
        setColors(dim: playState == .played)
        if playState == .currentlyPlaying || playState == .currentlyPaused {
            isPlayingView.isHidden = false
        } else {
            isPlayingView.isHidden = true
            seperatorView.isHidden = true
        }

        onLinkTapped = linkTapped
        self.chapter = chapter
        isPlayingView.backgroundColor = ThemeColor.playerContrast06()
        progressUpdated(animated: false)

        setUpSelectedChapterButton()

        toggleChapterButton.currentlyOn = chapter.shouldPlay

        isChapterToggleEnabled ? showSelectedChapterButton() : hideSelectedChapterButton()
    }

    private func setUpSelectedChapterButton() {
        toggleChapterButton.onImage = UIImage(named: "rounded-selected")
        toggleChapterButton.offImage = UIImage(named: "rounded-deselected")
        toggleChapterButton.tintColor = .white
        toggleChapterButton.isUserInteractionEnabled = false
    }

    private func hideSelectedChapterButton() {
        toggleChapterButton.isHidden = true
        chapterButtonWidth.constant = 20
    }

    private func showSelectedChapterButton() {
        toggleChapterButton.isHidden = false
        chapterButtonWidth.constant = 48
        setColors(dim: chapter?.isPlayable() == false)
    }

    /// Toggle the resolving spinner for this row. Driven from
    /// `ChaptersViewController`'s `resolvingIndexPath` in `cellForRowAt` so it
    /// survives cell reuse.
    func setResolving(_ resolving: Bool) {
        if resolving {
            resolvingSpinner.color = ThemeColor.playerContrast01()
            resolvingSpinner.startAnimating()
            chapterNumber.isHidden = true
        } else {
            // Only tear down when a spinner was actually shown (chapter number
            // hidden). Otherwise skip — touching `resolvingSpinner` here would
            // force-create the lazy view for every non-resolving row.
            guard chapterNumber.isHidden else { return }
            resolvingSpinner.stopAnimating()
            chapterNumber.isHidden = false
        }
    }

    @IBAction func linkTapped(_ sender: Any) {
        guard let chapter, let link = chapter.url, let url = URL(string: link), let linkTapped = onLinkTapped else { return }
        PlaybackManager.shared.trackChapterEvent(.chapterLinkClicked, properties: [
            "podcast_uuid": PlaybackManager.shared.currentPodcast?.uuid ?? "unknown",
            "episode_uuid": PlaybackManager.shared.currentEpisode?.uuid ?? "unknown",
            "chapter_title": chapter.title
        ])
        linkTapped(url)
    }


    @IBAction func toggleChapterTapped(_ sender: Any) {
        chapter?.shouldPlay.toggle()
        toggleChapterButton.currentlyOn.toggle()

        setColors(dim: chapter?.isPlayable() == false)

        if let currentEpisode = PlaybackManager.shared.currentEpisode, let index = chapter?.index {
            if chapter?.shouldPlay == true {
                currentEpisode.select(chapterIndex: index)
                track(.deselectChaptersChapterSelected)
            } else {
                currentEpisode.deselect(chapterIndex: index)
                track(.deselectChaptersChapterDeselected)
            }

            currentEpisode.deselectedChaptersModified = TimeFormatter.currentUTCTimeInMillis()

            DataManager.shared.save(episode: currentEpisode)
        }

        // Time left skips deselected chapters, so views showing it need to refresh even while paused.
        NotificationCenter.default.post(name: Constants.Notifications.chapterSelectionChanged, object: nil)
    }

    @objc func progressUpdated(animated: Bool = true) {
        guard let chapter, chapter == PlaybackManager.shared.currentChapters.visibleChapter else { return }

        layoutIfNeeded()

        let lapsedTime = PlaybackManager.shared.currentTime - chapter.effectiveStartTime
        // Clamp to [0, 1]: the playhead can sit before a generated chapter's
        // resolved start (detection uses the raw start), which would otherwise
        // give a negative width.
        let percentageLapsed = min(1, max(0, CGFloat(lapsedTime / chapter.duration.seconds)))

        if percentageLapsed.isFinite, !percentageLapsed.isNaN {
            progressViewWidth.constant = percentageLapsed * isPlayingView.frame.width
        } else {
            progressViewWidth.constant = 0
        }

        if animated {
            UIView.animate(withDuration: 0.95) {
                self.layoutIfNeeded()
            }
        } else { layoutIfNeeded() }
    }

    private func setColors(dim shouldDim: Bool) {
        linkView.alpha = shouldDim ? 0.5 : 1
        chapterName.textColor = shouldDim ? ThemeColor.playerContrast02() : ThemeColor.playerContrast01()
        chapterNumber.textColor = chapterName.textColor
        chapterLength.textColor = chapterName.textColor
    }

    private func track(_ event: AnalyticsEvent) {
        PlaybackManager.shared.trackChapterEvent(event, properties: ["podcast_uuid": PlaybackManager.shared.currentPodcast?.uuid ?? "unknown", "episode_uuid": PlaybackManager.shared.currentEpisode?.uuid ?? "unknown"])
    }
}
