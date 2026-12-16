import AutomatticRemoteLogging
import Foundation
import PocketCastsDataModel
import PocketCastsUtils
import UIKit

/// Opens and migrates the database before the rest of the app starts.
///
/// It runs off the main thread. Everything that uses the database waits for it to finish with
/// `whenReady(_:)`, and `AppStartupViewController` covers the app until then.
@MainActor
final class AppStartup: ObservableObject {
    static let shared = AppStartup()

    /// How long the startup runs before it counts as slow and the startup screen explains what's going on.
    static let slowThreshold: TimeInterval = 1.5

    enum State {
        case notStarted
        case running
        case failed(AppStartupFailure)
        case ready
    }

    @Published private(set) var state = State.notStarted

    var isReady: Bool {
        if case .ready = state { true } else { false }
    }

    private var readyActions: [@MainActor () -> Void] = []
    private let queue = DispatchQueue(label: "au.com.shiftyjelly.podcasts.startup", qos: .userInitiated)

    func start() {
        guard case .notStarted = state else { return }
        run()
    }

    /// Opens the database again after it couldn't be opened, and returns once it finishes.
    func retry() async {
        guard case .failed(let failure) = state, case .databaseUnavailable = failure.error else { return }
        await withCheckedContinuation { continuation in
            run {
                continuation.resume()
            }
        }
    }

    /// Starts the app after a migration failed, leaving the database on its previous schema.
    func continueAfterFailure() {
        guard case .failed(let failure) = state, case .migrationFailed = failure.error else { return }
        FileLog.shared.addMessage("AppStartup: continuing after the failed migration")
        becomeReady()
    }

    /// Runs `action` once the startup finishes, or right away if it already has.
    /// Actions run in the order they were added.
    func whenReady(_ action: @escaping @MainActor () -> Void) {
        if isReady {
            action()
        } else {
            readyActions.append(action)
        }
    }

    private func run(completion: (@MainActor () -> Void)? = nil) {
        let startDate = Date()
        let backgroundTask = AppBackgroundTask(name: "App startup")

        state = .running
        queue.async {
            let result: Result<Void, AppStartupError>
            do throws(AppStartupError) {
                try Self.openDatabase()
                result = .success(())
            } catch {
                result = .failure(error)
            }
            MainActor.runOrDispatch {
                self.finish(result, startDate: startDate)
                backgroundTask.end()
                completion?()
            }
        }
    }

    private func finish(_ result: Result<Void, AppStartupError>, startDate: Date) {
        let duration = Date().timeIntervalSince(startDate)
        let durationMs = Int(duration * 1000)
        switch result {
        case .success:
            FileLog.shared.addMessage("AppStartup: finished in \(startDate.elapsedTimeDescription)")
            if duration >= Self.slowThreshold {
                Analytics.track(.appStartupSlow, properties: ["duration_ms": durationMs])
            }
            becomeReady()
        case .failure(let error):
            let failure = AppStartupFailure(error: error)
            FileLog.shared.addMessage("AppStartup: failed after \(startDate.elapsedTimeDescription): \(failure.details)")
            CrashLoggingAdapter.shared?.crashLogging?.logError(error, tags: ["source": "app_startup"])
            Analytics.track(.appStartupFailed, properties: error.analyticsProperties.merging(["duration_ms": durationMs]) { $1 })
            state = .failed(failure)
        }
    }

    private func becomeReady() {
        state = .ready
        let actions = readyActions
        readyActions = []
        actions.forEach { $0() }
    }

    /// Opens the database, runs the migrations and loads the in-memory caches.
    nonisolated private static func openDatabase() throws(AppStartupError) {
        do {
            try DataManager.openSharedDatabase()
        } catch {
            throw .databaseUnavailable(error)
        }
        if let migrationError = DataManager.shared.migrationError {
            throw .migrationFailed(migrationError)
        }
    }
}

enum AppStartupError: Error {
    /// The database file couldn't be opened.
    case databaseUnavailable(Error)
    /// A migration failed and was rolled back.
    case migrationFailed(DatabaseMigrationError)

    var analyticsProperties: [String: Sendable] {
        switch self {
        case .databaseUnavailable(let error):
            ["error": "database_unavailable", "error_code": (error as NSError).code]
        case .migrationFailed(let error):
            ["error": "migration_failed", "error_code": Int(error.code), "migration_step": error.step]
        }
    }
}

struct AppStartupFailure {
    let error: AppStartupError
    /// The error, the app and OS versions and the free space when it failed, for the user to send to support.
    let details: String

    @MainActor
    init(error: AppStartupError) {
        self.error = error

        let errorDescription = switch error {
        case .databaseUnavailable(let error): String(describing: error)
        case .migrationFailed(let error): error.localizedDescription
        }
        let freeSpace = (try? URL.homeDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
            .map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "unknown"

        details = """
        \(errorDescription)

        Pocket Casts \(Settings.appVersion()) (\(Settings.buildNumber())), \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)
        Free space: \(freeSpace)
        """
    }
}
