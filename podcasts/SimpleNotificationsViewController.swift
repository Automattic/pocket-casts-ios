import Combine
import PocketCastsUtils
import UIKit

/// Selectors always run on the main thread. A notification posted off the main thread reaches them asynchronously,
/// unless the observer is removed first.
class SimpleNotificationsViewController: UIViewController {
    private var customObservers = [AnyHashable: AnyCancellable]()

    func addCustomObserver(_ name: Notification.Name, selector: Selector) {
        guard customObservers[name] == nil else { return }

        let center = NotificationCenter.default
        let observer = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] notification in
            nonisolated(unsafe) let notification = notification
            MainActor.runOrDispatch { [weak self] in
                guard let self, self.customObservers[name] != nil else { return }
                _ = self.perform(selector, with: notification)
            }
        }
        customObservers[name] = AnyCancellable { center.removeObserver(observer) }
    }

    func addCustomObserver(_ notification: MainActorNotification, selector: Selector) {
        guard customObservers[notification] == nil else { return }

        customObservers[notification] = NotificationCenter.default.observe(notification) { [weak self] in
            _ = self?.perform(selector)
        }
    }

    func removeAllCustomObservers() {
        customObservers.removeAll()
    }
}
