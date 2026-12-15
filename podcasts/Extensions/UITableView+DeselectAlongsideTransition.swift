import UIKit

extension UITableView {
    /// Deselects the selected rows along with a transition, the way `UITableViewController` does when a pushed
    /// controller is popped. When an interactive transition is cancelled, `onCancel` runs instead so the caller
    /// can select the row again.
    func deselectSelectedRows(alongside coordinator: UIViewControllerTransitionCoordinator?, onCancel: @escaping () -> Void) {
        let indexPaths = indexPathsForSelectedRows ?? []
        guard let coordinator else {
            indexPaths.forEach { deselectRow(at: $0, animated: true) }
            return
        }
        coordinator.animate(alongsideTransition: { _ in
            indexPaths.forEach { self.deselectRow(at: $0, animated: true) }
        }, completion: { context in
            if context.isCancelled {
                onCancel()
            }
        })
    }
}
