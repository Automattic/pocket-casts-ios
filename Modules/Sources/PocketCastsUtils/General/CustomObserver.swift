import Combine
import Foundation

/// Selectors always run on the main thread. A notification posted off the main thread reaches them asynchronously,
/// unless the observer is removed first.
@MainActor
open class CustomObserver: NSObject {
    private var customObservers = [Notification.Name: AnyCancellable]()

    public func addCustomObserver(_ name: Notification.Name, selector: Selector) {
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

    public func removeAllCustomObservers() {
        customObservers.removeAll()
    }
}
