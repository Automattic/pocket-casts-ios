import Foundation
import PocketCastsUtils

/// Runs an Up Next sync once the changes to the queue settle. Safe to use from any thread.
final class UpNextSyncTimer: Sendable {
    private let delay: TimeInterval
    private let interactionGracePeriod: TimeInterval
    private let sync: @MainActor @Sendable () -> Void

    private let task = Mutex<Task<Void, Never>?>(nil)
    private let lastUserInteractionTime = Mutex<Date?>(nil)

    init(delay: TimeInterval = 5, interactionGracePeriod: TimeInterval = 10, sync: @escaping @MainActor @Sendable () -> Void) {
        self.delay = delay
        self.interactionGracePeriod = interactionGracePeriod
        self.sync = sync
    }

    /// Schedules a sync, replacing the one that's already waiting.
    func start() {
        let newTask = Task { @MainActor in
            do {
                try await wait(for: delay)
                while let remainingDelay = remainingInteractionDelay() {
                    FileLog.shared.addMessage("PlaybackQueue: Delaying Up Next sync for \(Int(remainingDelay.rounded(.up))) seconds due to recent interaction")
                    try await wait(for: remainingDelay)
                }
                sync()
            } catch {}
        }

        let previousTask = task.withLock { task in
            defer { task = newTask }
            return task
        }
        previousTask?.cancel()
    }

    func recordUserInteraction(at date: Date) {
        lastUserInteractionTime.value = date
    }

    func remainingInteractionDelay(now: Date = Date()) -> TimeInterval? {
        guard let lastUserInteractionTime = lastUserInteractionTime.value else { return nil }

        let remaining = interactionGracePeriod - now.timeIntervalSince(lastUserInteractionTime)
        return remaining > 0 ? remaining : nil
    }

    @MainActor
    private func wait(for delay: TimeInterval) async throws {
        try await Task.sleep(for: .seconds(delay), clock: .suspending)
        try Task.checkCancellation()
    }
}
