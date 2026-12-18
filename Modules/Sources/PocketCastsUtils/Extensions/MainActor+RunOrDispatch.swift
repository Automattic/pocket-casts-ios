import Foundation

public extension MainActor {
    /// Runs `body` right away when called on the main thread, and dispatches it to the main queue otherwise.
    static func runOrDispatch(_ body: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(body)
        } else {
            DispatchQueue.main.async {
                body()
            }
        }
    }
}
