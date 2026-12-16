import Foundation

public extension NotificationCenter {
    /// Posts right away when called on the main thread. Otherwise, dispatches the post to the main queue and returns without waiting for the observers.
    static func postOnMainThread(notification: Notification.Name, object: Any? = nil, userInfo: [AnyHashable: Any]? = nil) {
        nonisolated(unsafe) let object = object
        nonisolated(unsafe) let userInfo = userInfo
        MainActor.runOrDispatch {
            NotificationCenter.default.post(name: notification, object: object, userInfo: userInfo)
        }
    }
}
