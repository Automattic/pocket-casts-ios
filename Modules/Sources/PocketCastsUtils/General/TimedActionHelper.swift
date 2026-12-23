import Foundation

/// Runs an action on the main thread after a delay. Safe to use from any thread.
public final class TimedActionHelper: Sendable {
    private let pendingTimerID = Mutex<UUID?>(nil)

    public init() {}

    /// Schedules `action`, replacing the one that's already waiting.
    public func startTimer(for time: TimeInterval, action: @escaping @MainActor @Sendable () -> Void) {
        let id = UUID()
        pendingTimerID.value = id

        MainActor.runOrDispatch {
            Timer.scheduledTimer(withTimeInterval: time, repeats: false) { _ in
                MainActor.assumeIsolated {
                    guard self.finishTimer(id) else { return }
                    action()
                }
            }
        }
    }

    public func cancelTimer() {
        pendingTimerID.value = nil
    }

    public func isTimerValid() -> Bool {
        pendingTimerID.value != nil
    }

    private func finishTimer(_ id: UUID) -> Bool {
        pendingTimerID.withLock { pendingID in
            guard pendingID == id else { return false }
            pendingID = nil
            return true
        }
    }
}
