import Combine
import Foundation

/// A notification that can only be posted from the main actor, so its observers always run on the main thread.
///
/// The name is private to this file because posting with it directly would skip the compile-time check.
public struct MainActorNotification: Hashable, Sendable {
    fileprivate let name: Notification.Name

    public init(_ rawValue: String) {
        name = Notification.Name(rawValue)
    }

    @MainActor
    public func post() {
        NotificationCenter.default.post(name: name, object: nil)
    }

    public func addObserver(_ observer: Any, selector: Selector) {
        NotificationCenter.default.addObserver(observer, selector: selector, name: name, object: nil)
    }

    public var publisher: AnyPublisher<Void, Never> {
        NotificationCenter.default.publisher(for: name)
            .map { _ in }
            .eraseToAnyPublisher()
    }
}

extension NotificationCenter {
    /// Calls the handler synchronously on every post, until the returned value is cancelled or deallocated.
    public func observe(_ notification: MainActorNotification, handler: @escaping @MainActor () -> Void) -> AnyCancellable {
        let observer = addObserver(forName: notification.name, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated {
                handler()
            }
        }
        return AnyCancellable { self.removeObserver(observer) }
    }
}
