import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import UIKit

class DiscoverFeaturedView: ThemeableView {

    static let baseHeight: CGFloat = 182
    static func scaledHeight(compatibleWith traitCollection: UITraitCollection? = nil) -> CGFloat {
        let metric = UIFontMetrics(forTextStyle: .title1)
        return max(baseHeight, metric.scaledValue(for: DiscoverFeaturedView.baseHeight, compatibleWith: traitCollection))
    }

    @IBOutlet var contentView: UIView!
    @IBOutlet var backgroundView: UIView!
    @IBOutlet var listType: RoundedLabel! {
        didSet {
            listType.style = .contrast02
            listType.font = .font(ofSize: 13, weight: .bold, scalingWith: .caption1)
            listType.adjustsFontForContentSizeCategory = true
            listType.numberOfLines = 2
        }
    }

    @IBOutlet var podcastImage: PodcastImageView!
    @IBOutlet var podcastTitle: ThemeableLabel! {
        didSet {
            podcastTitle.style = .contrast01
            podcastTitle.font = .font(ofSize: 22, weight: .bold, scalingWith: .title2, design: Theme.shared.headlineFontDesign)
            podcastTitle.adjustsFontForContentSizeCategory = true
            podcastTitle.numberOfLines = 3
        }
    }

    @IBOutlet var podcastAuthor: ThemeableLabel! {
        didSet {
            podcastAuthor.style = .contrast03
            podcastAuthor.font = .font(ofSize: 15, weight: .regular, scalingWith: .subheadline)
            podcastAuthor.adjustsFontForContentSizeCategory = true
            podcastAuthor.numberOfLines = 2
        }
    }

    @IBOutlet var rankingLabel: UILabel! {
        didSet {
            rankingLabel.font = .font(ofSize: 14, weight: .medium, scalingWith: .footnote)
            rankingLabel.adjustsFontForContentSizeCategory = true
            rankingLabel.numberOfLines = 1
        }
    }

    @IBOutlet var podcastImageLeadingConstraint: NSLayoutConstraint!
    @IBOutlet var subscribeButton: BouncyButton! {
        didSet {
            subscribeButton.onImage = UIImage(named: "discover_tick")
            subscribeButton.offImage = UIImage(named: "discover_add")
            subscribeButton.tintColor = ThemeColor.contrast02()

            subscribeButton.offAccessibilityLabel = L10n.follow
            subscribeButton.onAccessibilityLabel = L10n.unfollow
        }
    }

    var onSubscribe: (() -> Void)?
    private var discoverPodcast: DiscoverPodcast?

    /// The horizontal insets of the content, which the background runs under.
    var contentInsets: UIEdgeInsets {
        get { contentView.layoutMargins }
        set {
            guard newValue != contentView.layoutMargins else { return }
            contentView.layoutMargins = newValue
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        commonInit()
    }

    private func commonInit() {
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: DiscoverFeaturedView, _) in
            view.updateSize()
        }

        Bundle.main.loadNibNamed("DiscoverFeaturedView", owner: self, options: nil)
        contentView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentView)
        contentView.anchorToAllSidesOf(view: self)
        contentView.insetsLayoutMarginsFromSafeArea = false
        contentView.layoutMargins = .zero
        backgroundView.backgroundColor = AppTheme.defaultPodcastBackgroundColor
        setupAlternativeConstraints()
        updateSize()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func setSelectedState(_ selected: Bool) {
        podcastImage.alpha = selected ? 0.6 : 1.0
    }

    func populateFrom(_ discoverPodcast: DiscoverPodcast, isSubscribed: Bool, listName: String, isSponsored: Bool) {
        self.discoverPodcast = discoverPodcast
        listType.text = isSponsored ? L10n.discoverSponsored : listName.uppercased()
        listType.setLetterSpacing(1.57)

        let isExplicit = discoverPodcast.isExplicit ?? false
        if let title = discoverPodcast.title?.localized {
            if isExplicit {
                podcastTitle.attributedText = ExplicitBadgeHelper.attributedTitle(title, font: podcastTitle.font)
                podcastTitle.accessibilityLabel = ExplicitBadgeHelper.accessibilityTitle(title)
            } else {
                podcastTitle.text = title
                podcastTitle.accessibilityLabel = nil
            }
        }
        subscribeButton.setFollowAccessibilityLabels(podcastTitle: discoverPodcast.title?.localized)

        if let author = discoverPodcast.author {
            podcastAuthor.text = author
        }

        if let uuid = discoverPodcast.uuid {
            podcastImage.setPodcast(uuid: uuid, size: .grid)
        }
        subscribeButton.currentlyOn = isSubscribed

        subscribeButton.shouldAnimate = true
    }

    func populateFrom(_ discoverPodcast: DiscoverPodcast, listName: String) {
        self.discoverPodcast = discoverPodcast
        listType.text = listName.uppercased()

        if let title = discoverPodcast.title?.localized {
            podcastTitle.text = title
        }
        subscribeButton.setFollowAccessibilityLabels(podcastTitle: discoverPodcast.title?.localized)

        if let author = discoverPodcast.author {
            podcastAuthor.text = author
        }

        if let uuid = discoverPodcast.uuid {
            podcastImage.setPodcast(uuid: uuid, size: .grid)
        }
        subscribeButton.currentlyOn = false
        if let uuid = discoverPodcast.uuid {
            if let _ = DataManager.shared.findPodcast(uuid: uuid) {
                subscribeButton.currentlyOn = true
            }
        }

        subscribeButton.shouldAnimate = true
    }

    func showRanking() {
        rankingLabel.isHidden = false
        podcastImageLeadingConstraint.constant = 30
        layoutIfNeeded()
    }

    func setPodcastColor(_ color: UIColor) {
        let bgColor = ThemeColor.podcastUi03(podcastColor: color)
        UIView.animate(withDuration: Constants.Animation.defaultAnimationTime) { [weak self] in
            self?.backgroundView.backgroundColor = bgColor
        }
    }

    @IBAction func subscribeTapped(_ sender: AnyObject) {
        if !subscribeButton.currentlyOn {
            subscribeButton.currentlyOn = true
            onSubscribe?()
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.subscribeRequestedFromCell, object: self)
        }
    }

    func clearView() {
        podcastImage.clearArtwork()
        subscribeButton.shouldAnimate = false
        discoverPodcast = nil
    }

    // MARK: - Dynamic Type support

    @IBOutlet var titleTopConstraint: NSLayoutConstraint!
    @IBOutlet var titleLeadingConstraint: NSLayoutConstraint!

    var alternativeTitleTopConstraint: NSLayoutConstraint!
    var alternativeTitleLeadingConstraint: NSLayoutConstraint!

    func setupAlternativeConstraints() {
        alternativeTitleTopConstraint = podcastTitle.topAnchor.constraint(equalTo: podcastImage.bottomAnchor, constant: 8)
        alternativeTitleLeadingConstraint = podcastTitle.leadingAnchor.constraint(equalTo: podcastImage.leadingAnchor, constant: 0)
    }

    func updateSize() {
        let sizesToChange: Set<UIContentSizeCategory> = .init([UIContentSizeCategory.accessibilityExtraExtraExtraLarge, .accessibilityExtraExtraLarge, .accessibilityExtraLarge])
        let largeContentSize: Bool = sizesToChange.contains(traitCollection.preferredContentSizeCategory)
        if largeContentSize {
            podcastTitle.numberOfLines = 2
            podcastAuthor.numberOfLines = 1
            NSLayoutConstraint.deactivate([
                titleTopConstraint,
                titleLeadingConstraint
            ])
            NSLayoutConstraint.activate([
                alternativeTitleTopConstraint,
                alternativeTitleLeadingConstraint
            ])
        } else {
            podcastTitle.numberOfLines = 3
            podcastAuthor.numberOfLines = 2
            NSLayoutConstraint.deactivate([
                alternativeTitleTopConstraint,
                alternativeTitleLeadingConstraint
            ])
            NSLayoutConstraint.activate([
                titleTopConstraint,
                titleLeadingConstraint
            ])
        }
    }
}
