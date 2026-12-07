
import UIKit

protocol AutoScrollCollectionViewDelegate: UICollectionView {
    var timer: Timer? { get set }
    func initializeAutoScrollTimer()
    func scrolltoNextItem()
    func stopAutoScrollTimer()
}

class ThemeableCollectionView: UICollectionView, AutoScrollCollectionViewDelegate {
    var style: ThemeStyle = .primaryUi04 {
        didSet {
            updateColor()
        }
    }

    var themeOverride: Theme.ThemeType? {
        didSet {
            updateColor()
        }
    }

    override func awakeFromNib() {
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: Constants.Notifications.themeChanged, object: nil)
        updateColor()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func themeDidChange() {
        updateColor()
    }

    private func updateColor() {
        backgroundColor = AppTheme.colorForStyle(style, themeOverride: themeOverride)
        indicatorStyle = AppTheme.indicatorStyle()
    }

   // MARK: - Auto scroll handling
    var timer: Timer?

    private var isAutoScrollAllowed: Bool {
        !UIAccessibility.isReduceMotionEnabled && !UIAccessibility.isVoiceOverRunning
    }

    func initializeAutoScrollTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(timeInterval: 3.0, target: self, selector: #selector(scrolltoNextItem), userInfo: nil, repeats: true)
    }

    @objc func scrolltoNextItem() {
        guard isAutoScrollAllowed, bounds.width > 0 else { return }

        let nextIndex = Int(round(contentOffset.x / bounds.width)) + 1
        let indexPath = IndexPath(item: nextIndex, section: 0)
        if nextIndex < numberOfItems(inSection: 0) {
            scrollToItem(at: indexPath, at: .left, animated: true)
        } else if numberOfItems(inSection: 0) > 0 {
            scrollToItem(at: IndexPath(item: 0, section: 0), at: .left, animated: false)
        }
    }

    func stopAutoScrollTimer() {
        timer?.invalidate()
        timer = nil
    }
}
