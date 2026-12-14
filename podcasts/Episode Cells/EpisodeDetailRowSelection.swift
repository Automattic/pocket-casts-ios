import UIKit

/// A controller that reports when it starts being dismissed, along with the transition's coordinator.
protocol DismissalReporting: UIViewController {
    var willDismiss: ((UIViewControllerTransitionCoordinator?) -> Void)? { get set }
}

/// Keeps the row that opened an episode's details selected while they're on screen, and deselects it along with
/// their dismissal, the way `UITableViewController` does when a pushed controller is popped.
@MainActor
final class EpisodeDetailRowSelection {
    private let indexPathForEpisode: (String) -> IndexPath?
    private weak var tableView: UITableView?
    private var episodeUuid: String?

    /// `indexPathForEpisode` returns the episode's row, or `nil` when the row shouldn't be selected, such as
    /// during multi-select.
    init(indexPathForEpisode: @escaping (_ uuid: String) -> IndexPath?) {
        self.indexPathForEpisode = indexPathForEpisode
    }

    func keepRowSelected(in tableView: UITableView, forEpisode uuid: String, until controller: DismissalReporting) {
        self.tableView = tableView
        episodeUuid = uuid
        controller.willDismiss = { [weak self] coordinator in
            self?.deselectRow(alongside: coordinator, episodeUuid: uuid)
        }
    }

    /// Selects the row again after a reload, which clears the selection.
    func restoreSelection() {
        guard let episodeUuid, let tableView, let indexPath = indexPathForEpisode(episodeUuid) else { return }
        if tableView.indexPathForSelectedRow != indexPath {
            tableView.selectRow(at: indexPath, animated: false, scrollPosition: .none)
        }
    }

    /// When an interactive dismissal is cancelled, the row is selected again.
    private func deselectRow(alongside coordinator: UIViewControllerTransitionCoordinator?, episodeUuid uuid: String) {
        episodeUuid = nil
        guard let tableView else { return }
        let indexPaths = tableView.indexPathsForSelectedRows ?? []
        guard let coordinator else {
            indexPaths.forEach { tableView.deselectRow(at: $0, animated: true) }
            return
        }
        coordinator.animate(alongsideTransition: { _ in
            indexPaths.forEach { tableView.deselectRow(at: $0, animated: true) }
        }, completion: { [weak self] context in
            guard context.isCancelled, let self else { return }
            episodeUuid = uuid
            restoreSelection()
        })
    }
}
