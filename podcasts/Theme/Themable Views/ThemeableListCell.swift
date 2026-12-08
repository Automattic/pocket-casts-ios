import UIKit

class ThemeableListCell: UICollectionViewListCell {
    var style: ThemeStyle = .primaryUi02 {
        didSet {
            updateColor()
        }
    }

    var selectedStyle: ThemeStyle = .primaryUi02Active
    var iconStyle: ThemeStyle = .primaryIcon02
    var themeOverride: Theme.ThemeType? {
        didSet {
            updateColor()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        loadContent()
        automaticallyUpdatesBackgroundConfiguration = false
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: Constants.Notifications.themeChanged, object: nil)
        contentDidLoad()
        updateColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)

        var background = UIBackgroundConfiguration.clear()
        background.backgroundColor = AppTheme.colorForStyle(state.isHighlighted || state.isSelected ? selectedStyle : style, themeOverride: themeOverride)
        backgroundConfiguration = background
    }

    func contentDidLoad() {}

    private func loadContent() {
        let nib = UINib(nibName: String(describing: type(of: self)), bundle: nil)
        guard let content = nib.instantiate(withOwner: self).first as? UIView else { return }

        content.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            content.topAnchor.constraint(equalTo: contentView.topAnchor),
            content.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    @objc private func themeDidChange() {
        updateColor()
    }

    func handleThemeDidChange() {}

    func updateColor() {
        tintColor = AppTheme.colorForStyle(iconStyle, themeOverride: themeOverride)
        setNeedsUpdateConfiguration()

        handleThemeDidChange()
    }
}
