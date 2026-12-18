import UIKit

/// A screen whose selection delegate methods act as they do during the system's
/// two-finger multiple selection interaction while `multiSelectGestureInProgress` is `true`.
@MainActor
protocol MultiSelectGestureTracking: AnyObject {
    var multiSelectGestureInProgress: Bool { get set }
}

/// A cell that shows a selection checkmark while its list is in multi-select mode.
@MainActor
protocol MultiSelectCheckmarkCell: UIView {
    /// The checkmark, or `nil` while it isn't shown.
    var multiSelectCheckmark: UIView? { get }
    var isMultiSelectChecked: Bool { get }
}

/// Selects or deselects every row a single finger passes over when the drag starts
/// on a checkmark, like dragging down the checkmarks of a native list in edit mode.
final class MultiSelectSwipeGestureRecognizer: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var owner: MultiSelectGestureTracking?

    private var anchor: IndexPath?
    private var target: IndexPath?
    private var isSelecting = true
    /// The state each row in the current range had before the drag reached it.
    private var originalStates: [IndexPath: Bool] = [:]

    private var displayLink: CADisplayLink?
    private var lastAutoscrollTimestamp: CFTimeInterval?

    init(owner: MultiSelectGestureTracking) {
        self.owner = owner
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(handlePan))
        maximumNumberOfTouches = 1
        delegate = self
    }

    // MARK: - UIGestureRecognizerDelegate

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let scrollView else { return false }
        return checkmarkIndexPath(at: touch.location(in: scrollView)) != nil
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let scrollView else { return false }
        let velocity = velocity(in: scrollView)
        return abs(velocity.y) > abs(velocity.x)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer === scrollView?.panGestureRecognizer
    }

    // MARK: - Dragging

    @objc private func handlePan() {
        switch state {
        case .began:
            begin()
        case .changed:
            updateSelection()
        default:
            end()
        }
    }

    private func begin() {
        guard let scrollView else { return }
        let location = location(in: scrollView)
        let translation = translation(in: scrollView)
        let startLocation = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
        guard let indexPath = checkmarkIndexPath(at: startLocation) else { return }
        owner?.multiSelectGestureInProgress = true
        anchor = indexPath
        isSelecting = !isSelected(indexPath)
        updateSelection()
        startAutoscroll()
    }

    private func end() {
        displayLink?.invalidate()
        displayLink = nil
        lastAutoscrollTimestamp = nil
        anchor = nil
        target = nil
        originalStates.removeAll()
        owner?.multiSelectGestureInProgress = false
    }

    private func updateSelection() {
        guard let scrollView, let anchor else { return }
        let location = location(in: scrollView)
        if let indexPath = indexPath(at: CGPoint(x: scrollView.bounds.midX, y: location.y)) {
            target = indexPath
        }
        guard let target else { return }

        let range = indexPaths(from: anchor, to: target)
        let rangeSet = Set(range)
        for (indexPath, wasSelected) in originalStates where !rangeSet.contains(indexPath) {
            setSelected(wasSelected, at: indexPath)
            originalStates[indexPath] = nil
        }
        for indexPath in range where originalStates[indexPath] == nil && canSelect(indexPath) {
            originalStates[indexPath] = isSelected(indexPath)
            setSelected(isSelecting, at: indexPath)
        }
    }

    // MARK: - Autoscroll

    private func startAutoscroll() {
        let displayLink = CADisplayLink(target: self, selector: #selector(autoscroll))
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
    }

    @objc private func autoscroll(_ displayLink: CADisplayLink) {
        defer { lastAutoscrollTimestamp = displayLink.timestamp }
        guard let scrollView, let lastAutoscrollTimestamp else { return }

        let edgeHeight: CGFloat = 60
        let maximumSpeed: CGFloat = 1200
        let inset = scrollView.adjustedContentInset
        let visibleTop = scrollView.bounds.minY + inset.top
        let visibleBottom = scrollView.bounds.maxY - inset.bottom
        let y = location(in: scrollView).y

        let speed: CGFloat
        if y < visibleTop + edgeHeight {
            speed = -maximumSpeed * min(1, (visibleTop + edgeHeight - y) / edgeHeight)
        } else if y > visibleBottom - edgeHeight {
            speed = maximumSpeed * min(1, (y - visibleBottom + edgeHeight) / edgeHeight)
        } else {
            return
        }

        let minOffset = -inset.top
        let maxOffset = max(minOffset, scrollView.contentSize.height - scrollView.bounds.height + inset.bottom)
        let delta = speed * CGFloat(displayLink.timestamp - lastAutoscrollTimestamp)
        let offset = min(maxOffset, max(minOffset, scrollView.contentOffset.y + delta))
        guard offset != scrollView.contentOffset.y else { return }

        scrollView.contentOffset.y = offset
        updateSelection()
    }

    // MARK: - List

    private var scrollView: UIScrollView? {
        view as? UIScrollView
    }

    private func indexPath(at point: CGPoint) -> IndexPath? {
        switch view {
        case let tableView as UITableView: tableView.indexPathForRow(at: point)
        case let collectionView as UICollectionView: collectionView.indexPathForItem(at: point)
        default: nil
        }
    }

    private func cell(at indexPath: IndexPath) -> UIView? {
        switch view {
        case let tableView as UITableView: tableView.cellForRow(at: indexPath)
        case let collectionView as UICollectionView: collectionView.cellForItem(at: indexPath)
        default: nil
        }
    }

    /// Returns the row whose checkmark area contains the point: the checkmark and the
    /// space between it and the edge of the cell.
    private func checkmarkIndexPath(at point: CGPoint) -> IndexPath? {
        guard let scrollView,
              let indexPath = indexPath(at: point),
              let cell = cell(at: indexPath) as? MultiSelectCheckmarkCell,
              let checkmark = cell.multiSelectCheckmark else {
            return nil
        }
        let cellFrame = cell.convert(cell.bounds, to: scrollView)
        let checkmarkFrame = checkmark.convert(checkmark.bounds, to: scrollView).insetBy(dx: -8, dy: 0)
        let minX = checkmarkFrame.midX < cellFrame.midX ? cellFrame.minX : checkmarkFrame.minX
        let maxX = checkmarkFrame.midX < cellFrame.midX ? checkmarkFrame.maxX : cellFrame.maxX
        return (minX...maxX).contains(point.x) ? indexPath : nil
    }

    private func canSelect(_ indexPath: IndexPath) -> Bool {
        switch view {
        case let tableView as UITableView:
            guard let delegate = tableView.delegate, delegate.responds(to: #selector(UITableViewDelegate.tableView(_:willSelectRowAt:))) else { return true }
            return delegate.tableView?(tableView, willSelectRowAt: indexPath) == indexPath
        case let collectionView as UICollectionView:
            return collectionView.delegate?.collectionView?(collectionView, shouldSelectItemAt: indexPath) ?? true
        default:
            return false
        }
    }

    private func isSelected(_ indexPath: IndexPath) -> Bool {
        if let cell = cell(at: indexPath) as? MultiSelectCheckmarkCell {
            return cell.isMultiSelectChecked
        }
        return (view as? MultiSelectList)?.indexPathsForSelectedRows?.contains(indexPath) == true
    }

    private func setSelected(_ isSelected: Bool, at indexPath: IndexPath) {
        guard isSelected != self.isSelected(indexPath), let list = view as? MultiSelectList else { return }
        if isSelected {
            list.selectIndexPath(indexPath)
        } else {
            list.deselectIndexPath(indexPath)
        }
    }

    /// Returns the index paths from `start` to `end`, inclusive, in the order the drag reaches them.
    private func indexPaths(from start: IndexPath, to end: IndexPath) -> [IndexPath] {
        guard let list = view as? MultiSelectList else { return [] }
        let (first, last) = start <= end ? (start, end) : (end, start)
        var indexPaths: [IndexPath] = []
        for section in first.section...last.section {
            let firstRow = section == first.section ? first.item : 0
            let lastRow = section == last.section ? last.item : list.numberOfRows(inSection: section) - 1
            guard firstRow <= lastRow else { continue }
            for row in firstRow...lastRow {
                indexPaths.append(IndexPath(item: row, section: section))
            }
        }
        return start <= end ? indexPaths : indexPaths.reversed()
    }
}
