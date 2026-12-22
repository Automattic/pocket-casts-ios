import UIKit

/// A screen whose selection delegate methods act as they do during the system's
/// two-finger multiple selection interaction while `multiSelectGestureInProgress` is `true`.
@MainActor
protocol MultiSelectGestureTracking: AnyObject {
    /// Identifies an item the way the screen's selection does, whatever row it is in.
    associatedtype MultiSelectItemID: Hashable

    var multiSelectGestureInProgress: Bool { get set }

    /// The item in the row, or `nil` if the row has no item that can be selected.
    func multiSelectItemID(at indexPath: IndexPath) -> MultiSelectItemID?
    func isMultiSelectItemSelected(_ id: MultiSelectItemID) -> Bool
}

/// A cell that shows a selection checkmark while its list is in multi-select mode.
@MainActor
protocol MultiSelectCheckmarkCell: UIView {
    /// The checkmark, or `nil` while it isn't shown.
    var multiSelectCheckmark: UIView? { get }
}

extension MultiSelectCheckmarkCell {
    /// Applies `changes`, growing `fill` out of the empty `ring` when the checkmark becomes checked
    /// and shrinking it back into the ring when it becomes unchecked. With Reduce Motion, crossfades `checkmark`.
    ///
    /// Setting the cell's checked state must stop `fill`'s animations and reset its transform.
    func animateCheckmark(_ checkmark: UIView, ring: UIView, fill: UIView, isChecked: Bool, changes: @escaping () -> Void) {
        guard !UIAccessibility.isReduceMotionEnabled else {
            UIView.transition(with: checkmark, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction], animations: changes)
            return
        }
        let collapsed = CGAffineTransform(scaleX: 0.01, y: 0.01)
        if isChecked {
            let uncheckedRing = (ring.backgroundColor, ring.layer.borderWidth)
            changes()
            let checkedRing = (ring.backgroundColor, ring.layer.borderWidth)
            (ring.backgroundColor, ring.layer.borderWidth) = uncheckedRing
            fill.transform = collapsed
            UIView.animate(springDuration: 0.4, bounce: 0.3, initialSpringVelocity: 0, delay: 0, options: .allowUserInteraction) {
                fill.transform = .identity
            } completion: { finished in
                guard finished else { return }
                (ring.backgroundColor, ring.layer.borderWidth) = checkedRing
            }
        } else {
            changes()
            fill.isHidden = false
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn, .allowUserInteraction]) {
                fill.transform = collapsed
            } completion: { finished in
                guard finished else { return }
                fill.isHidden = true
                fill.transform = .identity
            }
        }
    }
}

/// Selects or deselects every row a single finger passes over when the drag starts
/// on a checkmark, like dragging down the checkmarks of a native list in edit mode.
final class MultiSelectSwipeGestureRecognizer<Owner: MultiSelectGestureTracking>: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    private typealias ItemID = Owner.MultiSelectItemID

    private weak var owner: Owner?

    private var anchor: (indexPath: IndexPath, id: ItemID)?
    private var target: IndexPath?
    private var isSelecting = true
    /// The item in each row of the current range, and whether it was selected before the drag reached it.
    private var originalStates: [IndexPath: (id: ItemID, wasSelected: Bool)] = [:]

    private var displayLink: CADisplayLink?
    private var lastAutoscrollTimestamp: CFTimeInterval?

    init(owner: Owner) {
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
        guard let scrollView, let owner else { return }
        let location = location(in: scrollView)
        let translation = translation(in: scrollView)
        let startLocation = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
        guard let indexPath = checkmarkIndexPath(at: startLocation),
              let id = owner.multiSelectItemID(at: indexPath) else {
            return
        }
        owner.multiSelectGestureInProgress = true
        anchor = (indexPath, id)
        isSelecting = !owner.isMultiSelectItemSelected(id)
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

    /// Ends the drag and keeps the selection it made so far.
    private func cancel() {
        end()
        isEnabled = false
        isEnabled = true
    }

    private func updateSelection() {
        guard let scrollView, let owner, let anchor else { return }
        let rowsShowSameItems = owner.multiSelectItemID(at: anchor.indexPath) == anchor.id
            && originalStates.allSatisfy { owner.multiSelectItemID(at: $0.key) == $0.value.id }
        guard rowsShowSameItems else {
            cancel()
            return
        }
        let location = location(in: scrollView)
        if let indexPath = indexPath(at: CGPoint(x: scrollView.bounds.midX, y: location.y)) {
            target = indexPath
        }
        guard let target else { return }

        let range = indexPaths(from: anchor.indexPath, to: target)
        let rangeSet = Set(range)
        for (indexPath, state) in originalStates where !rangeSet.contains(indexPath) {
            setSelected(state.wasSelected, id: state.id, at: indexPath)
            originalStates[indexPath] = nil
        }
        for indexPath in range where originalStates[indexPath] == nil {
            guard let id = owner.multiSelectItemID(at: indexPath), canSelect(indexPath) else { continue }
            originalStates[indexPath] = (id, owner.isMultiSelectItemSelected(id))
            setSelected(isSelecting, id: id, at: indexPath)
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

    private func setSelected(_ isSelected: Bool, id: ItemID, at indexPath: IndexPath) {
        guard let owner, isSelected != owner.isMultiSelectItemSelected(id), let list = view as? MultiSelectList else { return }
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
        for section in stride(from: first.section, through: min(last.section, list.numberOfSections - 1), by: 1) {
            let rowCount = list.numberOfRows(inSection: section)
            let firstRow = section == first.section ? first.item : 0
            let lastRow = section == last.section ? min(last.item, rowCount - 1) : rowCount - 1
            guard firstRow <= lastRow else { continue }
            for row in firstRow...lastRow {
                indexPaths.append(IndexPath(item: row, section: section))
            }
        }
        return start <= end ? indexPaths : indexPaths.reversed()
    }
}
