import Foundation

/// Notification observers whose handlers always run on the main thread.
///
/// A notification posted on the main thread reaches its handler right away. One posted on another thread reaches
/// it asynchronously on the main queue, and it's dropped if the observer is removed before then. Observing a name
/// that's already observed does nothing, so it's safe to call `observe` each time a screen appears.
///
/// Observers are removed by `removeAll()` or when this object is deallocated.
@MainActor
public final class NotificationObservers {
    private let center: NotificationCenter
    private var observers: [Notification.Name: Observer] = [:]

    public init(center: NotificationCenter = .default) {
        self.center = center
    }

    /// Calls `handler` with `target`, which is held weakly.
    ///
    /// Use the target passed to `handler` instead of capturing `self`.
    public func observe<Target: AnyObject>(_ name: Notification.Name, on target: Target, _ handler: @escaping @MainActor (Target, Notification) -> Void) {
        observe(name) { [weak target] notification in
            guard let target else { return }
            handler(target, notification)
        }
    }

    /// The notification center keeps `handler` alive until the observer is removed, so capture `self` weakly
    /// or use `observe(_:on:_:)`.
    public func observe(_ name: Notification.Name, _ handler: @escaping @MainActor (Notification) -> Void) {
        guard observers[name] == nil else { return }

        let observer = Observer(center: center)
        observer.token = center.addObserver(forName: name, object: nil, queue: nil) { [weak observer] notification in
            nonisolated(unsafe) let notification = notification
            MainActor.runOrDispatch { [weak observer] in
                guard observer != nil else { return }
                handler(notification)
            }
        }
        observers[name] = observer
    }

    public func removeAll() {
        observers.removeAll()
    }

    /// Stops observing when deallocated.
    @MainActor
    private final class Observer {
        private let center: NotificationCenter
        nonisolated(unsafe) var token: NSObjectProtocol?

        init(center: NotificationCenter) {
            self.center = center
        }

        deinit {
            if let token {
                center.removeObserver(token)
            }
        }
    }
}
