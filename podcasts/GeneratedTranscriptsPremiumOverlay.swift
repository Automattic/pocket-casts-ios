import UIKit
import PocketCastsUtils
import PocketCastsServer
import SwiftUI

class GeneratedTranscriptsPremiumOverlay: UIViewController, AnalyticsSourceProvider {
    var dismissTranscript: (() -> Void)?
    var purchaseSuccessfull: (() -> Void)?

    private let playbackManager: TranscriptPlaybackManaging
    let analyticsSource: AnalyticsSource
    let model = PlusPricingInfoModel()

    /// The player background. When it's set
    /// before the view loads, the overlay covers the top of the transcript with a copy of it
    /// instead of a solid color, so it blends in with the rest of the player.
    weak var largeScreenBackground: PlayerArtworkBackgroundView?

    private lazy var largeScreenBackgroundCopy: PlayerArtworkBackgroundView = {
        let copy = PlayerArtworkBackgroundView()
        copy.translatesAutoresizingMaskIntoConstraints = false
        return copy
    }()

    private lazy var largeScreenBackgroundContainer: UIView = {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.clipsToBounds = true
        container.layer.mask = largeScreenBackgroundMask
        return container
    }()

    private var largeScreenBackgroundConstraints: [NSLayoutConstraint] = []

    private lazy var largeScreenBackgroundMask: CAGradientLayer = {
        let mask = CAGradientLayer()
        mask.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        return mask
    }()

    private lazy var stackView: UIStackView = {
        let stackView = UIStackView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .horizontal
        stackView.alignment = .center
        return stackView
    }()

    private lazy var closeButton: TintableImageButton! = {
        let closeButton = TintableImageButton()
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.setImage(UIImage(named: "close"), for: .normal)
        closeButton.tintColor = closeButtonColor
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        return closeButton
    }()

    private lazy var badge: UIImageView = {
        let badge = UIImageView(image: UIImage(named: "plusBadge"))
        badge.backgroundColor = .clear
        badge.translatesAutoresizingMaskIntoConstraints = false
        return badge
    }()

    private lazy var titleLabel: UILabel = {
        let title = UILabel()
        title.translatesAutoresizingMaskIntoConstraints = false
        title.text = L10n.generatedTranscriptsOverlayTitle
        title.numberOfLines = 0
        title.font = .font(ofSize: 22, weight: .bold, scalingWith: .title1)
        title.adjustsFontForContentSizeCategory = true
        title.textColor = titleColor
        title.backgroundColor = .clear
        title.textAlignment = .center
        return title
    }()

    private lazy var descriptionLabel: UILabel = {
        let description = UILabel()
        description.translatesAutoresizingMaskIntoConstraints = false
        description.text = L10n.generatedTranscriptsOverlayDescription
        description.numberOfLines = 0
        description.font = .font(ofSize: 14, weight: .regular, scalingWith: .subheadline)
        description.adjustsFontForContentSizeCategory = true
        description.textColor = descriptionColor
        description.backgroundColor = .clear
        description.textAlignment = .center
        return description
    }()

    private lazy var scrollView: UIScrollView = {
        let view = UIScrollView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.contentInsetAdjustmentBehavior = .never
        return view
    }()

    private static let badgeTopMargin: CGFloat = 56

    private var badgeTopConstraint: NSLayoutConstraint?

    private lazy var paywallButton: UIButton = {
        var config = UIButton.Configuration.filled()

        config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24)
        config.cornerStyle = .medium
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = UIFont.font(ofSize: 18, weight: .bold, scalingWith: .headline)
            return outgoing
        }

        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.configuration?.baseBackgroundColor = UIColor(hex: "#FFD846")
        button.configuration?.title = ""
        button.titleLabel?.numberOfLines = 2
        button.titleLabel?.textAlignment = .center
        button.configuration?.baseForegroundColor = UIColor(hex: "#181818")
        button.addTarget(self, action: #selector(paywallButtonTapped), for: .touchUpInside)
        return button
    }()

    private lazy var blurEffectView: BlurEffectView = {
        let blurEffectView = BlurEffectView(blurIntensity: 0.2)
        blurEffectView.translatesAutoresizingMaskIntoConstraints = false
        return blurEffectView
    }()

    private var gradientColor: UIColor {
        showFromEpisode ? ThemeColor.primaryUi01(): PlayerColorHelper.playerBackgroundColor01()
    }

    private var titleColor: UIColor {
        showFromEpisode ? ThemeColor.primaryText01(): .white
    }

    private var descriptionColor: UIColor {
        showFromEpisode ? ThemeColor.primaryText02(): .white.withAlphaComponent(0.5)
    }

    private var backgroundColor: UIColor {
        showFromEpisode ? ThemeColor.primaryUi01().withAlphaComponent(0.70) : PlayerColorHelper.playerBackgroundColor01().withAlphaComponent(0.45)
    }

    private var closeButtonColor: UIColor {
        showFromEpisode ? ThemeColor.primaryText01() : ThemeColor.primaryIcon02()
    }

    private lazy var topGradient: GradientView = {
        let gradientView = GradientView(firstColor: gradientColor, secondColor: gradientColor.withAlphaComponent(0))
        gradientView.translatesAutoresizingMaskIntoConstraints = false
        return gradientView
    }()

    private lazy var activityIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.translatesAutoresizingMaskIntoConstraints = false
        indicator.color = .black
        indicator.hidesWhenStopped = true
        return indicator
    }()

    private var showFromEpisode: Bool {
        analyticsSource == .episode
    }

    init(playbackManager: TranscriptPlaybackManaging, analyticsSource: AnalyticsSource = .player) {
        self.playbackManager = playbackManager
        self.analyticsSource = analyticsSource
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupView()

        activityIndicator.startAnimating()

        model.loadPrices {  [weak self] in
            guard let self else { return }
            self.activityIndicator.stopAnimating()

            if let offer = model.pricingInfo(for: .plus, frequency: .yearly)?.offer {
                paywallButton.setTitle(offer.claimText, for: .normal)
            } else {
                paywallButton.setTitle(L10n.plusSubscribeTo, for: .normal)
            }
        }
    }

    func didAppear() {
        NotificationCenter.default.addObserver(self, selector: #selector(subscriptionStatusDidChange), name: ServerNotifications.subscriptionStatusChanged, object: nil)
        track(event: .transcriptGeneratedPaywallShown)
    }

    func didDisappear() {
        NotificationCenter.default.removeObserver(self)
        track(event: .transcriptGeneratedPaywallDismissed)
    }

    private func setupView() {
        view.backgroundColor = showFromEpisode || largeScreenBackground != nil ? .clear : backgroundColor

        view.addSubview(blurEffectView)
        view.addSubview(topGradient)

        let topSolidView = UIView()
        topSolidView.backgroundColor = showFromEpisode ? ThemeColor.primaryUi01() : PlayerColorHelper.playerBackgroundColor01()
        topSolidView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topSolidView)

        if let largeScreenBackground {
            topSolidView.isHidden = true
            topGradient.isHidden = true
            view.clipsToBounds = true
            largeScreenBackground.addCopy(largeScreenBackgroundCopy)
            largeScreenBackgroundContainer.addSubview(largeScreenBackgroundCopy)
            view.addSubview(largeScreenBackgroundContainer)
            largeScreenBackgroundContainer.anchorToAllSidesOf(view: view)
            scrollView.delegate = self
        }

        if showFromEpisode {
            let overlay = UIView()
            overlay.backgroundColor = backgroundColor
            overlay.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(overlay)
            overlay.anchorToAllSidesOf(view: view)
        }

        view.addSubview(scrollView)
        view.addSubview(stackView)
        scrollView.addSubview(badge)
        scrollView.addSubview(titleLabel)
        scrollView.addSubview(descriptionLabel)
        view.addSubview(paywallButton)
        view.addSubview(activityIndicator)

        stackView.addArrangedSubview(closeButton)
        stackView.addArrangedSubview(UIView())

        let readableContentGuideMargin = 12.0
        let topMargin = showFromEpisode ? 24.0 : 0.0
        let paywallButtonBottomMargin: CGFloat = showFromEpisode ? -readableContentGuideMargin : 0.0

        let badgeTopConstraint = badge.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: Self.badgeTopMargin + view.safeAreaInsets.top)
        self.badgeTopConstraint = badgeTopConstraint

        NSLayoutConstraint.activate(
            [
                blurEffectView.topAnchor.constraint(equalTo: view.topAnchor),
                blurEffectView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                blurEffectView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                blurEffectView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                stackView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: topMargin),
                stackView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
                stackView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
                closeButton.heightAnchor.constraint(equalToConstant: 44),
                closeButton.widthAnchor.constraint(equalToConstant: 44),
                scrollView.topAnchor.constraint(equalTo: view.topAnchor),
                scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                badge.centerXAnchor.constraint(equalTo: titleLabel.centerXAnchor),
                badgeTopConstraint,
                titleLabel.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 24),
                titleLabel.leadingAnchor.constraint(equalTo: view.readableContentGuide.leadingAnchor, constant: readableContentGuideMargin),
                titleLabel.trailingAnchor.constraint(equalTo: view.readableContentGuide.trailingAnchor, constant: -readableContentGuideMargin),
                descriptionLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 16),
                descriptionLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                descriptionLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
                descriptionLabel.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -50),
                topGradient.topAnchor.constraint(equalTo: descriptionLabel.topAnchor),
                topGradient.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                topGradient.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                topGradient.bottomAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 50.0),
                topSolidView.topAnchor.constraint(equalTo: view.topAnchor),
                topSolidView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                topSolidView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                topSolidView.bottomAnchor.constraint(equalTo: topGradient.topAnchor),
                paywallButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: paywallButtonBottomMargin),
                paywallButton.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                paywallButton.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
                paywallButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 56),
                activityIndicator.centerXAnchor.constraint(equalTo: paywallButton.centerXAnchor),
                activityIndicator.centerYAnchor.constraint(equalTo: paywallButton.centerYAnchor)
            ]
        )
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        badgeTopConstraint?.constant = Self.badgeTopMargin + view.safeAreaInsets.top
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // Inset bottom of scroll content by button height + spacing
        let buttonHeight = paywallButton.frame.height
        let spacing: CGFloat = 10 // padding above + below button
        let bottomInset = buttonHeight + spacing + view.safeAreaInsets.bottom
        scrollView.contentInset.bottom = bottomInset
        scrollView.verticalScrollIndicatorInsets.bottom = bottomInset

        alignLargeScreenBackgroundCopy()
        updateLargeScreenBackgroundCopy()
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)

        alignLargeScreenBackgroundCopy()
    }

    /// Lines the copy up with the background it copies whenever they're in the same window.
    private func alignLargeScreenBackgroundCopy() {
        guard let largeScreenBackground, let window = view.window, largeScreenBackground.window === window,
              largeScreenBackgroundConstraints.first?.isActive != true else { return }

        if largeScreenBackgroundConstraints.isEmpty {
            largeScreenBackgroundConstraints = [
                largeScreenBackgroundCopy.leadingAnchor.constraint(equalTo: largeScreenBackground.leadingAnchor),
                largeScreenBackgroundCopy.topAnchor.constraint(equalTo: largeScreenBackground.topAnchor),
                largeScreenBackgroundCopy.widthAnchor.constraint(equalTo: largeScreenBackground.widthAnchor),
                largeScreenBackgroundCopy.heightAnchor.constraint(equalTo: largeScreenBackground.heightAnchor)
            ]
        }
        NSLayoutConstraint.activate(largeScreenBackgroundConstraints)
    }

    /// Fades the copy out under the description like the solid color and its gradient do.
    private func updateLargeScreenBackgroundCopy() {
        guard largeScreenBackground != nil else { return }

        scrollView.layoutIfNeeded()
        let bounds = largeScreenBackgroundContainer.bounds
        let descriptionFrame = view.convert(descriptionLabel.bounds, from: descriptionLabel)
        guard bounds.height > 0 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        largeScreenBackgroundMask.frame = bounds
        largeScreenBackgroundMask.locations = [
            0,
            NSNumber(value: descriptionFrame.minY / bounds.height),
            NSNumber(value: (descriptionFrame.maxY + 50) / bounds.height)
        ]
        CATransaction.commit()
    }

    @objc private func closeTapped() {
        dismissTranscript?()
    }

    @objc private func paywallButtonTapped() {
        track(event: .transcriptGeneratedPaywallSubscribeTapped)
        if analyticsSource == .player {
            NavigationManager.shared.showUpsellView(from: self, source: .generatedTranscripts)
        } else {
            let controller = OnboardingFlow.shared.begin(flow: .plusUpsell, source: .generatedTranscripts, context: [:], traitCollection: traitCollection)
            self.parent?.present(controller, animated: true, completion: nil)
        }
    }

    @objc nonisolated private func subscriptionStatusDidChange() {
        DispatchQueue.main.async { [weak self] in
            if SubscriptionHelper.hasActiveSubscription(), SyncManager.isUserLoggedIn() {
                self?.purchaseSuccessfull?()
            }
        }
    }

    private func track(event: AnalyticsEvent) {
        guard let episodeUUID = playbackManager.episodeUUID,
              let podcastUUID = playbackManager.podcastUUID else {
            return
        }
        Analytics.track(event, properties: ["episode_uuid": episodeUUID, "podcast_uuid": podcastUUID, "source": analyticsSource.rawValue])
    }
}

extension GeneratedTranscriptsPremiumOverlay: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateLargeScreenBackgroundCopy()
    }
}
