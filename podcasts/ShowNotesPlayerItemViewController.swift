import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import SafariServices
import SJUtils
import UIKit
import WebKit

@MainActor
class ShowNotesPlayerItemViewController: PlayerItemViewController, @preconcurrency SFSafariViewControllerDelegate, WKNavigationDelegate {
    @IBOutlet var episodeTitle: UILabel! {
        didSet {
            episodeTitle.font = UIFont.font(ofSize: 22, weight: .bold, scalingWith: .title2, design: Theme.shared.headlineFontDesign)
            episodeTitle.adjustsFontForContentSizeCategory = true
            episodeTitle.numberOfLines = 0
        }
    }
    @IBOutlet var publishedDate: UILabel! {
        didSet {
            publishedDate.font = UIFont.font(ofSize: 15, weight: .regular, scalingWith: .subheadline)
            publishedDate.adjustsFontForContentSizeCategory = true
            publishedDate.numberOfLines = 0
        }
    }
    @IBOutlet var duration: UILabel! {
        didSet {
            duration.font = UIFont.font(ofSize: 15, weight: .regular, scalingWith: .subheadline)
            duration.adjustsFontForContentSizeCategory = true
            duration.numberOfLines = 0
        }
    }
    @IBOutlet var durationImageView: UIImageView!
    @IBOutlet var dateImageView: UIImageView!

    @IBOutlet var dividerHeight: NSLayoutConstraint! {
        didSet {
            applyHairlineWidth(to: dividerHeight)
        }
    }

    @IBOutlet var showNotesScrollView: UIScrollView!

    private var downloadingShowNotes = false
    private var lastEpisodeUuidRendered = ""

    private var showNotesWebView: WKWebView!
    private var safariViewController: SFSafariViewController?
    private var webViewInsetConstraints: [NSLayoutConstraint] = []

    /// Moves the show notes in from both sides.
    var webViewHorizontalInset: CGFloat = 0 {
        didSet {
            webViewInsetConstraints.first?.constant = webViewHorizontalInset
            webViewInsetConstraints.last?.constant = -webViewHorizontalInset
        }
    }

    @IBOutlet var showNotesHolderView: UIView!
    @IBOutlet var loadingIndicator: UIActivityIndicatorView!
    @IBOutlet var showNotesViewHeight: NSLayoutConstraint!

    @IBOutlet var topDivider: ThemeDividerView! {
        didSet {
            topDivider.style = .playerContrast03
        }
    }

    private var episode: Episode?
    private var chipsStack: UIStackView?
    private let topFadeMask = CAGradientLayer()
    private let topFadeHeight: CGFloat = 40
    private var contentOffsetObservation: NSKeyValueObservation?

    override func viewDidLoad() {
        super.viewDidLoad()

        setupChipsStack()

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: ShowNotesPlayerItemViewController, _) in
            controller.updateSize()
        }

        setupWebView()
        setupTopFade()
        updateColors()
        updateSize()
    }

    private func setupWebView() {
        showNotesWebView = WKWebView(frame: showNotesHolderView.bounds)

        showNotesWebView.translatesAutoresizingMaskIntoConstraints = false
        showNotesHolderView.addSubview(showNotesWebView)
        webViewInsetConstraints = [
            showNotesWebView.leadingAnchor.constraint(equalTo: showNotesHolderView.leadingAnchor, constant: webViewHorizontalInset),
            showNotesWebView.trailingAnchor.constraint(equalTo: showNotesHolderView.trailingAnchor, constant: -webViewHorizontalInset)
        ]
        NSLayoutConstraint.activate(webViewInsetConstraints + [
            showNotesWebView.topAnchor.constraint(equalTo: showNotesHolderView.topAnchor),
            showNotesWebView.bottomAnchor.constraint(equalTo: showNotesHolderView.bottomAnchor)
        ])

        showNotesWebView.scrollView.indicatorStyle = Theme.usesLightPlayer ? .black : .white
        showNotesWebView.allowsLinkPreview = true
        showNotesWebView.navigationDelegate = self
        showNotesWebView.scrollView.isDirectionalLockEnabled = true
        showNotesWebView.scrollView.isScrollEnabled = false
        showNotesWebView.allowsBackForwardNavigationGestures = true

        showNotesWebView.isOpaque = false
        showNotesWebView.backgroundColor = UIColor.clear
        showNotesWebView.scrollView.backgroundColor = UIColor.clear
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateTopFade()
    }

    override func willBeAddedToPlayer() {
        updateShowNotes()
        addObservers()
        showNotesScrollView.delegate = scrollViewHandler
    }

    override func willBeRemovedFromPlayer() {
        removeAllCustomObservers()
        showNotesScrollView.delegate = nil
    }

    override func themeDidChange() {
        episodeTitle.font = UIFont.font(ofSize: 22, weight: .bold, scalingWith: .title2, design: Theme.shared.headlineFontDesign)
        updateColors()
    }

    private func addObservers() {
        addCustomObserver(Constants.Notifications.playbackStarting, selector: #selector(updateShowNotes))
        addCustomObserver(Constants.Notifications.playbackTrackChanged, selector: #selector(updateShowNotes))
        addCustomObserver(UIApplication.willEnterForegroundNotification, selector: #selector(handleWillEnterForeground))
    }

    @objc private func handleWillEnterForeground() {
        // when there's memory pressure it's possible for the WKWebView to destroy the contents of what's in there and not bring it back, so reload it here
        lastEpisodeUuidRendered = ""
        updateShowNotes()
    }

    @objc private func updateShowNotes() {
        guard let episode = PlaybackManager.shared.currentEpisode as? Episode else { return }
        self.episode = episode
        let pubDate = DateFormatHelper.shared.longLocalizedFormat(episode.publishedDate)
        publishedDate.text = pubDate
        duration.text = TimeFormatter.shared.minutesFormatted(time: episode.duration)

        // everything below here is expensive to do every single update, so limit it to when the episode changes
        if lastEpisodeUuidRendered == episode.uuid { return }
        updateColors()
        episodeTitle.text = episode.displayableTitle()

        loadShowNotes()

        lastEpisodeUuidRendered = episode.uuid
    }

    private func updateColors() {
        view.backgroundColor = usesLargeScreenStyle ? .clear : PlayerColorHelper.playerBackgroundColor01()
        episodeTitle.textColor = ThemeColor.playerContrast01()
        dateImageView.tintColor = ThemeColor.playerContrast02()
        durationImageView.tintColor = ThemeColor.playerContrast02()
        duration.textColor = AppTheme.colorForStyle(.playerContrast02)
        publishedDate.textColor = AppTheme.colorForStyle(.playerContrast02)
    }

    // MARK: - Top fade

    private func setupTopFade() {
        view.layer.mask = topFadeMask
        contentOffsetObservation = showNotesScrollView.observe(\.contentOffset) { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.updateTopFade()
            }
        }
    }

    private func updateTopFade() {
        let height = view.bounds.height
        guard height > 0 else { return }

        let progress = min(max(showNotesScrollView.contentOffset.y / topFadeHeight, 0), 1)
        let opacities: [CGFloat] = [0, 0.16, 0.5, 0.84, 1]

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topFadeMask.frame = view.bounds
        topFadeMask.colors = opacities.map { UIColor.black.withAlphaComponent(1 - progress * (1 - $0)).cgColor }
        topFadeMask.locations = opacities.indices.map { NSNumber(value: Double(topFadeHeight / height) * Double($0) / Double(opacities.count - 1)) }
        CATransaction.commit()
    }

    // MARK: - Show Notes

    private func loadShowNotes() {
        if downloadingShowNotes { return }

        guard let episode else { return }

        loadingIndicator.startAnimating()

        Task { [lastEpisodeUuidRendered, weak self] in
            if let showNotes = try? await ShowInfoCoordinator.shared.loadShowNotes(podcastUuid: episode.parentIdentifier(), episodeUuid: episode.uuid) {
                self?.downloadingShowNotes = false

                let shouldResetScrollOffset = lastEpisodeUuidRendered != episode.uuid && !lastEpisodeUuidRendered.isEmpty
                self?.displayShowNotes(showNotes, shouldResetScrollOffset: shouldResetScrollOffset)

                // if we get back the no show notes available message, make sure next update we try again
                if showNotes == CacheServerHandler.noShowNotesMessage {
                    self?.lastEpisodeUuidRendered = ""
                }
            }
        }
    }

    private func linkTintColor() -> UIColor {
        PlayerColorHelper.playerHighlightColor01(for: Theme.ThemeType.dark)
    }

    private func displayShowNotes(_ showNotes: String?, shouldResetScrollOffset: Bool = true) {
        guard let episode else { return }

        DispatchQueue.main.async { [weak self] in
            guard let strongSelf = self else { return }

            strongSelf.loadingIndicator.stopAnimating()
            let tintColor = strongSelf.linkTintColor()
            if let showNotes {
                let isCurrentEpisode = PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid)
                let formattedNotes = ShowNotesFormatter.format(showNotes: showNotes, tintColor: tintColor, convertTimesToLinks: isCurrentEpisode, bgColor: nil, textColor: ThemeColor.playerContrast01())
                strongSelf.showNotesWebView.loadHTMLString(formattedNotes, baseURL: URL(fileURLWithPath: Bundle.main.bundlePath))
                // We need to ensure that the scroll view offset is back at 0,0 to cater for instances
                // where the user scrolled the previous show notes
                // See https://github.com/Automattic/pocket-casts-ios/issues/651

                if shouldResetScrollOffset {
                    strongSelf.showNotesScrollView.setContentOffset(CGPointZero, animated: false)
                }
            }
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, navigationAction.navigationType == .linkActivated else {
            decisionHandler(.allow)
            return
        }

        if url.host == "localhost" {
            guard let fragment = url.fragment else {
                decisionHandler(.cancel)
                return
            }

            let components = fragment.components(separatedBy: "=")
            if components.count < 2 {
                decisionHandler(.cancel)
                return
            }

            let timeToSkipTo = SJCommonUtils.colonFormattedString(toTime: components[1])
            if timeToSkipTo >= 0 {
                containerDelegate?.scrollToNowPlaying()
                SwiftUtils.performAfterDelayOnMainThread(0.4, closure: {
                    PlaybackManager.shared.seekTo(time: timeToSkipTo)
                })
            }
        } else if Settings.openLinks {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        } else {
            if URLHelper.isValidScheme(url.scheme) {
                safariViewController = SFSafariViewController(with: url)
                safariViewController?.delegate = self

                SceneHelper.rootViewController()?.present(safariViewController!, animated: true, completion: nil)

                Analytics.track(.playerShowNotesLinkTapped, properties: ["episode_uuid": lastEpisodeUuidRendered])
            } else if URLHelper.isMailtoScheme(url.scheme), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        }

        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        showNotesWebView.evaluateJavaScript("document.readyState", completionHandler: { [weak self] complete, _ in
            guard let self,
                  let result = complete as? String,
                  result == "complete" // ensure that the load of HTML is complete and not in another loading state
            else {
                return
            }
            updateScrollSize()
        })
    }

    func updateScrollSize() {
        showNotesWebView.evaluateJavaScript("document.body.scrollHeight", completionHandler: { [weak self] height, _ in
            guard let strongSelf = self, let cgHeight = height as? CGFloat else { return }

            strongSelf.showNotesViewHeight.constant = CGFloat(cgHeight) + Constants.Values.extraShowNotesVerticalSpacing
            strongSelf.view.layoutIfNeeded()
        })
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        safariViewController?.delegate = nil
        safariViewController = nil
    }

    // MARK: - Dynamic type

    private func setupChipsStack() {
        guard let row = dateImageView.superview else { return }

        let dateChip = UIStackView(arrangedSubviews: [dateImageView, publishedDate])
        let durationChip = UIStackView(arrangedSubviews: [durationImageView, duration])
        for chip in [dateChip, durationChip] {
            chip.spacing = 6
            chip.alignment = .center
        }

        let chipsStack = UIStackView(arrangedSubviews: [dateChip, durationChip])
        chipsStack.spacing = 14
        chipsStack.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(chipsStack)
        NSLayoutConstraint.activate([
            chipsStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 20),
            chipsStack.trailingAnchor.constraint(lessThanOrEqualTo: row.trailingAnchor, constant: -20),
            chipsStack.topAnchor.constraint(equalTo: row.topAnchor),
            chipsStack.bottomAnchor.constraint(equalTo: row.bottomAnchor)
        ])
        self.chipsStack = chipsStack
    }

    private func updateSize() {
        let metric = UIFontMetrics(forTextStyle: .largeTitle)
        let size = max(metric.scaledValue(for: 24), 24)
        durationImageView.updateSizeConstraints(to: size)
        dateImageView.updateSizeConstraints(to: size)

        let isStacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        chipsStack?.axis = isStacked ? .vertical : .horizontal
        chipsStack?.alignment = isStacked ? .leading : .fill
        publishedDate.numberOfLines = isStacked ? 0 : 1
        duration.numberOfLines = isStacked ? 0 : 1
    }
}
