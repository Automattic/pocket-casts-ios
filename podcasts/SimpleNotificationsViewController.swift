import Combine
import PocketCastsServer
import UIKit

/// Selectors run on the posting thread. That must be the main thread, except for `offMainNotifications`,
/// whose selectors hop to main themselves. Debug builds assert it.
class SimpleNotificationsViewController: UIViewController {
    nonisolated private static let offMainNotifications: Set<Notification.Name> = [
        ServerNotifications.episodeTypeOrLengthChanged,
        ServerNotifications.podcastRefreshFailed,
        ServerNotifications.podcastRefreshThrottled,
        ServerNotifications.podcastsRefreshed,
        ServerNotifications.subscriptionStatusChanged,
        ServerNotifications.syncCompleted,
        ServerNotifications.syncFailed,
        ServerNotifications.syncProgressImportedPodcasts,
        ServerNotifications.syncProgressPodcastCount,
        ServerNotifications.syncProgressPodcastUpto,
        ServerNotifications.syncStarted,
        ServerNotifications.userEpisodeUploadProgress,
        ServerNotifications.userEpisodeUploadStatusChanged,
        ServerNotifications.userEpisodesRefreshFailed,
        ServerNotifications.userEpisodesRefreshed,
        .userLoginDidChange
    ]

    private var customObservers = [Notification.Name: AnyCancellable]()

    func addCustomObserver(_ name: Notification.Name, selector: Selector) {
        guard customObservers[name] == nil else { return }

        let center = NotificationCenter.default
        let observer = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] notification in
            assert(Thread.isMainThread || Self.offMainNotifications.contains(name), "\(name.rawValue) was posted off the main thread")
            _ = self?.perform(selector, with: notification)
        }
        customObservers[name] = AnyCancellable { center.removeObserver(observer) }
    }

    func removeAllCustomObservers() {
        customObservers.removeAll()
    }
}
