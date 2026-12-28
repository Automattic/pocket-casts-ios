import UIKit

class MultiSelectActionCell: ThemeableCell {
    @IBOutlet var nameLabel: ThemeableLabel!
    @IBOutlet var iconView: UIImageView! {
        didSet {
            iconView.tintColor = AppTheme.colorForStyle(.primaryInteractive01, themeOverride: themeOverride)
        }
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        super.setSelected(selected, animated: animated)
        ensureCorrectReorderColor()
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        ensureCorrectReorderColor()
    }

    private func ensureCorrectReorderColor() {
        let theme = themeOverride ?? Theme.shared.activeTheme

        overrideUserInterfaceStyle = theme.isDark ? .dark : .light
    }

    override func handleThemeDidChange() {
        nameLabel.themeOverride = themeOverride
        iconView.tintColor = AppTheme.colorForStyle(.primaryInteractive01, themeOverride: themeOverride)
        ensureCorrectReorderColor()
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        MainActor.assumeIsolated {
            updateSize()

            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: MultiSelectActionCell, _) in
                view.updateSize()
            }
        }
    }

    private func updateSize() {
        let metric = UIFontMetrics(forTextStyle: .largeTitle)
        let iconSize = max(24, metric.scaledValue(for: 24))

        iconView.updateSizeConstraints(to: iconSize)
    }
}
