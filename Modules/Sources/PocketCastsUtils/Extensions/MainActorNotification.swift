import Foundation

/// A notification that can only be posted from the main actor, so its observers always run on the main thread.
///
/// Subscribe with `name`, from any thread. Post with `post(object:userInfo:)` and never with `name` directly,
/// because that skips the compile-time check.
public struct MainActorNotification: Sendable {
    public let name: Notification.Name

    public init(_ rawValue: String) {
        name = Notification.Name(rawValue)
    }

    @MainActor
    public func post(object: Any? = nil, userInfo: [AnyHashable: Any]? = nil) {
        NotificationCenter.default.post(name: name, object: object, userInfo: userInfo)
    }
}
