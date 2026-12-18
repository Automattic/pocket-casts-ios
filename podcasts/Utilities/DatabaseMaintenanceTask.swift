import BackgroundTasks
import PocketCastsDataModel
import PocketCastsUtils
import UIKit

/// Rebuilds the database with `VACUUM` in a background processing task, which the system runs
/// while the device is idle and charging.
final class DatabaseMaintenanceTask {
    static let shared = DatabaseMaintenanceTask()

    private static let identifier = "au.com.shiftyjelly.podcasts.DatabaseMaintenance"

    private var vacuum: Task<Bool, Never>?

    /// Call before the app finishes launching.
    func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.identifier, using: .main) { [weak self] task in
            self?.run(task)
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.vacuum?.cancel()
        }
    }

    func scheduleIfNeeded() {
        guard FeatureFlag.backgroundDatabaseVacuum.enabled, vacuum == nil, DataManager.shared.needsVacuum() else {
            return
        }
        let request = BGProcessingTaskRequest(identifier: Self.identifier)
        request.requiresExternalPower = true
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            FileLog.shared.addMessage("Could not schedule database maintenance: \(error.localizedDescription)")
        }
    }

    private func run(_ task: BGTask) {
        FileLog.shared.addMessage("Database maintenance started")
        guard !PlaybackManager.shared.isPlaying else {
            FileLog.shared.addMessage("Database maintenance postponed during playback")
            task.setTaskCompleted(success: false)
            scheduleIfNeeded()
            return
        }

        let vacuum = Task.detached(priority: .background) {
            await DataManager.shared.vacuumDatabase()
        }
        self.vacuum = vacuum
        task.expirationHandler = {
            FileLog.shared.addMessage("Database maintenance expired")
            vacuum.cancel()
        }
        Task { @MainActor in
            let succeeded = await vacuum.value
            FileLog.shared.addMessage("Database maintenance finished, success: \(succeeded)")
            self.vacuum = nil
            task.setTaskCompleted(success: succeeded)
            self.scheduleIfNeeded()
        }
    }
}
