import UIKit

class ThemeableCell: UITableViewCell, ReusableTableCell {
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

    class var usesNativeSelection: Bool { false }

    override func awakeFromNib() {
        super.awakeFromNib()

        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: Constants.Notifications.themeChanged, object: nil)
        updateColor()
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: Constants.Notifications.themeChanged, object: nil)
        updateColor()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        guard !Self.usesNativeSelection else {
            super.setHighlighted(highlighted, animated: animated)
            return
        }
        setHighlightedState(highlighted)
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        guard !Self.usesNativeSelection else {
            super.setSelected(selected, animated: animated)
            return
        }
        setHighlightedState(selected)
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)

        guard Self.usesNativeSelection else { return }
        var background = UIBackgroundConfiguration.listPlainCell().updated(for: state)
        if let style = backgroundStyle(for: state) {
            background.backgroundColor = AppTheme.colorForStyle(style, themeOverride: themeOverride)
        } else {
            let isDark = (themeOverride ?? Theme.shared.activeTheme).isDark
            background.backgroundColor = background.backgroundColor?.resolvedColor(with: traitCollection.modifyingTraits {
                $0.userInterfaceStyle = isDark ? .dark : .light
            })
        }
        backgroundConfiguration = background
    }

    func backgroundStyle(for state: UICellConfigurationState) -> ThemeStyle? {
        state.isHighlighted || state.isSelected || state.isSwiped ? nil : style
    }

    @objc private func themeDidChange() {
        updateColor()
    }

    func handleThemeDidChange() {}

    func updateColor() {
        if Self.usesNativeSelection {
            automaticallyUpdatesBackgroundConfiguration = false
            setNeedsUpdateConfiguration()
        } else {
            updateBgColor(AppTheme.colorForStyle(style, themeOverride: themeOverride))
        }
        accessoryView?.tintColor = AppTheme.colorForStyle(iconStyle, themeOverride: themeOverride)
        tintColor = AppTheme.colorForStyle(iconStyle, themeOverride: themeOverride)

        handleThemeDidChange()
    }

    private func setHighlightedState(_ highlighted: Bool) {
        if highlighted {
            updateBgColor(AppTheme.colorForStyle(selectedStyle, themeOverride: themeOverride))
        } else {
            updateBgColor(AppTheme.colorForStyle(style, themeOverride: themeOverride))
        }
    }

    private func updateBgColor(_ color: UIColor) {
        contentView.backgroundColor = color
        backgroundColor = color
        accessoryView?.backgroundColor = color
    }
}

class ThemeableCellWithoutSelection: ThemeableCell {
    override func setSelected(_ selected: Bool, animated: Bool) {}
    override func setHighlighted(_ highlighted: Bool, animated: Bool) {}
}

extension UITableViewCell {
    func updateAccessoryLayoutMargins() {
        insetsLayoutMarginsFromSafeArea = false
        preservesSuperviewLayoutMargins = false
        layoutMargins = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: safeAreaInsets.right > 0 ? safeAreaInsets.right + 20 : 0)
    }
}
