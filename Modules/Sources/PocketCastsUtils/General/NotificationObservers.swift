import Combine
import Foundation

/// Notification observers whose handlers always run on the main thread.
///
/// A notification posted on the main thread reaches its handler right away. One posted on another thread reaches
/// it asynchronously on the main queue, and it's dropped if the observer is removed before then. Observing a name
/// that's already observed does nothing, so it's safe to call `observe` each time a screen appears.
///
/// Observers are removed by `removeAll()` or when this object is deallocated. Capture `self` weakly in handlers:
/// the notification center keeps each handler alive until its observer is removed.
@MainActor
public final class NotificationObservers {
    private let center: NotificationCenter
    private var observers: [Notification.Name: Observer] = [:]
    private var nextID = 0

    public init(center: NotificationCenter = .default) {
        self.center = center
    }

    public func observe(_ name: Notification.Name, _ handler: @escaping @MainActor (Notification) -> Void) {
        guard observers[name] == nil else { return }

        nextID += 1
        let id = nextID
        let center = center
        let token = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] notification in
            nonisolated(unsafe) let notification = notification
            MainActor.runOrDispatch { [weak self] in
                guard self?.observers[name]?.id == id else { return }
                handler(notification)
            }
        }
        observers[name] = Observer(id: id, cancellable: AnyCancellable { center.removeObserver(token) })
    }

    public func removeAll() {
        observers.removeAll()
    }

    private struct Observer {
        let id: Int
        let cancellable: AnyCancellable
    }
}
