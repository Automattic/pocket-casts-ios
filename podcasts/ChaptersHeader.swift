import UIKit
import PocketCastsServer

class ChaptersHeader: UIView {
    weak var delegate: ChaptersHeaderDelegate?

    var isTogglingChapters = false

    /// Set in the large screen player, where the chapters are inset from the edges: the divider
    /// lines up with the chapter separators and has room above and below it.
    var usesLargeScreenStyle = false {
        didSet {
            guard usesLargeScreenStyle != oldValue else { return }
            NSLayoutConstraint.deactivate(usesLargeScreenStyle ? dividerConstraints : largeScreenDividerConstraints)
            NSLayoutConstraint.activate(usesLargeScreenStyle ? largeScreenDividerConstraints : dividerConstraints)
        }
    }

    private lazy var dividerConstraints = [
        divider.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        divider.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        divider.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -2.0),
        generatedWarningLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4)
    ]

    private lazy var largeScreenDividerConstraints = [
        divider.leadingAnchor.constraint(equalTo: container.safeAreaLayoutGuide.leadingAnchor, constant: 20),
        divider.trailingAnchor.constraint(equalTo: container.safeAreaLayoutGuide.trailingAnchor, constant: -20),
        divider.topAnchor.constraint(equalTo: generatedWarningLabel.bottomAnchor, constant: 12),
        divider.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
    ]

    private lazy var container: UIView = {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        return container
    }()

    private lazy var chaptersLabel: UILabel = {
        let label = UILabel()
        label.textColor = Theme.playerForegroundColor
        label.font = .font(ofSize: 12, scalingWith: .largeTitle)
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private var generatedHeightConstraint: NSLayoutConstraint?

    private lazy var generatedWarningLabel: UILabel = {
        let label = UILabel()
        label.textColor = ThemeColor.playerContrast02()
        label.font = .font(ofSize: 14, scalingWith: .largeTitle)
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = L10n.chaptersGeneratedWarningMessage
        generatedHeightConstraint = label.heightAnchor.constraint(equalToConstant: 0)
        return label
    }()

    private lazy var toggleButton: UIButton = {
        let button = UIButton(configuration: .plain())
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(L10n.skipChapters, for: .normal)
        button.setTitleColor(Theme.playerForegroundColor, for: .normal)
        button.addTarget(self, action: #selector(toggleChapterSelection), for: .touchUpInside)
        button.contentHorizontalAlignment = .trailing
        button.titleLabel?.lineBreakMode = .byWordWrapping
        button.configuration?.imagePadding = 8
        button.configuration?.imagePlacement = .trailing
        button.configuration?.image = lockIcon
        button.configuration?.titleTextAttributesTransformer =
           UIConfigurationTextAttributesTransformer { incoming in
             var outgoing = incoming
             outgoing.font = .font(ofSize: 12, scalingWith: .largeTitle)
             return outgoing
         }
        return button
    }()

    private lazy var divider: UIView = {
        let divider = UIView()
        divider.backgroundColor = Theme.playerForegroundColor.withAlphaComponent(0.15)
        divider.translatesAutoresizingMaskIntoConstraints = false
        return divider
    }()

    private var lockIcon: UIImage? {
        PaidFeature.deselectChapters.isUnlocked ? nil : (PaidFeature.deselectChapters.tier == .patron ? UIImage(named: "patron-heart") : UIImage(named: "plusGold"))
    }

    // MARK: - Config
    override init(frame: CGRect) {
        super.init(frame: frame)

        configure()
        updateChapterLabel()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)

        configure()
    }

    func update() {
        updateChapterLabel()
        updateButtonLabel()
        updateButtonIcon()
        generatedHeightConstraint?.isActive = !PlaybackManager.shared.chaptersAreGenerated
    }

    private func configure() {
        container.addSubview(chaptersLabel)
        container.addSubview(toggleButton)
        addSubview(container)
        container.anchorToAllSidesOf(view: self)
        container.addSubview(generatedWarningLabel)
        container.addSubview(divider)
        setUpConstraints()
    }

    @objc private func toggleChapterSelection() {
        delegate?.toggleTapped()
    }

    private func updateChapterLabel() {
        let chapterCount = PlaybackManager.shared.chapterCount(onlyPlayable: true)
        let hiddenChapterCount = PlaybackManager.shared.chapterCount(onlyPlayable: false) - chapterCount
        var label = chapterCount > 1 ? L10n.numberOfChapters(chapterCount) : L10n.singleChapter
        if hiddenChapterCount > 0 {
            label += " • \(L10n.numberOfHiddenChapters(hiddenChapterCount))"
        }
        chaptersLabel.text = label
    }

    private func updateButtonLabel() {
        let buttonTitle = isTogglingChapters ? L10n.done : L10n.skipChapters
        toggleButton.setTitle(buttonTitle, for: .normal)
    }

    private func updateButtonIcon() {
        toggleButton.configuration?.image = lockIcon
    }

    private func setUpConstraints() {
        NSLayoutConstraint.activate([
            divider.heightAnchor.constraint(equalToConstant: 1),

            chaptersLabel.leadingAnchor.constraint(equalTo: container.layoutMarginsGuide.leadingAnchor),
            chaptersLabel.topAnchor.constraint(equalTo: container.layoutMarginsGuide.topAnchor),
            chaptersLabel.trailingAnchor.constraint(greaterThanOrEqualTo: toggleButton.leadingAnchor, constant: 8),
            chaptersLabel.widthAnchor.constraint(equalTo: container.widthAnchor, multiplier: 0.40),

            toggleButton.trailingAnchor.constraint(equalTo: container.layoutMarginsGuide.trailingAnchor),
            toggleButton.topAnchor.constraint(equalTo: container.layoutMarginsGuide.topAnchor),
            toggleButton.bottomAnchor.constraint(equalTo: chaptersLabel.bottomAnchor),
            toggleButton.widthAnchor.constraint(equalTo: container.widthAnchor, multiplier: 0.5),

            generatedWarningLabel.leadingAnchor.constraint(equalTo: container.layoutMarginsGuide.leadingAnchor),
            generatedWarningLabel.topAnchor.constraint(equalTo: chaptersLabel.bottomAnchor, constant: 2),
            generatedWarningLabel.trailingAnchor.constraint(equalTo: container.layoutMarginsGuide.trailingAnchor),

            container.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ] + dividerConstraints)
        chaptersLabel.setContentHuggingPriority(.defaultLow, for: .vertical)
        toggleButton.setContentHuggingPriority(.defaultLow, for: .vertical)

        chaptersLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        toggleButton.setContentCompressionResistancePriority(.required, for: .vertical)
        generatedWarningLabel.setContentCompressionResistancePriority(.required, for: .vertical)
    }
}

protocol ChaptersHeaderDelegate: AnyObject {
    func toggleTapped()
}
