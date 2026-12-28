import UIKit

class EpisodeLimitCell: ThemeableCell {
    @IBOutlet var limitMessage: UILabel!

    @IBOutlet var bottomDividerHeight: NSLayoutConstraint! {
        didSet {
            applyHairlineWidth(to: bottomDividerHeight)
        }
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        MainActor.assumeIsolated {
            style = .primaryUi04
        }
    }

    override func setSelected(_ selected: Bool, animated: Bool) {}
    override func setHighlighted(_ highlighted: Bool, animated: Bool) {}
}
