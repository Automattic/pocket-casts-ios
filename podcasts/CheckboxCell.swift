
import UIKit

class CheckboxCell: ThemeableCell {
    @IBOutlet var selectButton: BouncyButton! {
        didSet {
            selectButton.onImage = UIImage(named: "checkbox-selected")
            selectButton.offImage = UIImage(named: "checkbox-unselected")
        }
    }

    @IBOutlet var episodeTitle: ThemeableLabel! {
        didSet {
            episodeTitle.font = UIFont.font(ofSize: 16, weight: .medium, scalingWith: .callout)
            episodeTitle.adjustsFontForContentSizeCategory = true
        }
    }

    var filterColor: UIColor? {
        didSet {
            updateButtonColor()
        }
    }

    private var tickImageView: UIImageView!
    override func awakeFromNib() {
        super.awakeFromNib()

        MainActor.assumeIsolated {
            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: CheckboxCell, _) in
                view.updateSize()
            }

            let tickImage = UIImage(named: "tick")
            tickImageView = UIImageView(frame: CGRect(x: 2, y: 2, width: 20, height: 20))
            tickImageView.image = tickImage
            tickImageView.tintColor = ThemeColor.primaryInteractive02()
            selectButton.imageView?.addSubview(tickImageView)
        }
    }

    func setSelectedState(_ selected: Bool) {
        selectButton.currentlyOn = selected
        tickImageView?.isHidden = !selected
    }

    override func handleThemeDidChange() {
        tickImageView?.tintColor = ThemeColor.primaryInteractive02()
        updateButtonColor()
    }

    private func updateButtonColor() {
        guard let filterColor else { return }

        selectButton.tintColor = ThemeColor.filterInteractive01(filterColor: filterColor)
    }

    // MARK: - Dynamic Type Updates

    private func updateSize() {
        let metric = UIFontMetrics(forTextStyle: .largeTitle)

        let iconSize = max(24, metric.scaledValue(for: 24))

        selectButton.updateSizeConstraints(to: iconSize)
    }
}
