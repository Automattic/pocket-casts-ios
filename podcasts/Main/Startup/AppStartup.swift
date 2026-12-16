import AutomatticRemoteLogging
import Foundation
import PocketCastsDataModel
import PocketCastsUtils
import UIKit

/// Runs the startup sequence that has to finish before the rest of the app starts: opening and
/// migrating the database, then the database maintenance that comes with app updates.
///
/// The sequence runs off the main thread. Everything that uses the database waits for it to
/// finish with `whenReady(_:)`, and `AppStartupViewController` covers the app until then.
@MainActor
final class AppStartup: ObservableObject {
    static let shared = AppStartup()

    enum Step: CaseIterable {
        /// Opens the database, runs the migrations and loads the in-memory caches.
        case openDatabase
        /// Updates the indexes and drops the unused columns, once.
        case cleanUpDatabase
        /// Rebuilds the database to reclaim free space, after an app update.
        case optimizeDatabase
    }

    enum State {
        case notStarted
        case running(Step)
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
        run(from: .openDatabase)
    }

    /// Runs the sequence again after the database couldn't be opened, and returns once it finishes.
    func retry() async {
        guard case .failed(let failure) = state, case .databaseUnavailable = failure.error else { return }
        await withCheckedContinuation { continuation in
            run(from: .openDatabase) {
                continuation.resume()
            }
        }
    }

    /// Finishes the sequence after a migration failed, leaving the database on its previous schema.
    func continueAfterFailure() {
        guard case .failed(let failure) = state, case .migrationFailed = failure.error else { return }
        FileLog.shared.addMessage("AppStartup: continuing after the failed migration")
        run(from: .cleanUpDatabase)
    }

    /// Runs `action` once the startup sequence finishes, or right away if it already has.
    /// Actions run in the order they were added.
    func whenReady(_ action: @escaping @MainActor () -> Void) {
        if isReady {
            action()
        } else {
            readyActions.append(action)
        }
    }

    private func run(from firstStep: Step, completion: (@MainActor () -> Void)? = nil) {
        let steps = Step.allCases.drop { $0 != firstStep }
        let startDate = Date()
        let backgroundTask = AppBackgroundTask(name: "App startup")

        state = .running(firstStep)
        queue.async {
            let result: Result<Void, AppStartupError>
            do throws(AppStartupError) {
                for step in steps {
                    try Self.perform(step) { step in
                        MainActor.runOrDispatch {
                            self.state = .running(step)
                        }
                    }
                }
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
        switch result {
        case .success:
            FileLog.shared.addMessage("AppStartup: finished in \(startDate.elapsedTimeDescription)")
            state = .ready
            let actions = readyActions
            readyActions = []
            actions.forEach { $0() }
        case .failure(let error):
            let failure = AppStartupFailure(error: error)
            FileLog.shared.addMessage("AppStartup: failed after \(startDate.elapsedTimeDescription): \(failure.details)")
            CrashLoggingAdapter.shared?.crashLogging?.logError(error, tags: ["source": "app_startup"])
            state = .failed(failure)
        }
    }

    /// Runs `step`, calling `report` first if it has any work to do.
    nonisolated private static func perform(_ step: Step, report: (Step) -> Void) throws(AppStartupError) {
        switch step {
        case .openDatabase:
            report(step)
            do {
                try DataManager.openSharedDatabase()
            } catch {
                throw .databaseUnavailable(error)
            }
            if let migrationError = DataManager.shared.migrationError {
                throw .migrationFailed(migrationError)
            }
        case .cleanUpDatabase:
            guard !Settings.upgradedIndexes else { return }
            report(step)
            DataManager.shared.cleanUp()
            Settings.upgradedIndexes = true
        case .optimizeDatabase:
            let appVersion = Settings.appVersion()
            guard FeatureFlag.runVacuumOnVersionUpdate.enabled, appVersion != Settings.lastAppVersionThatRunVacuum else { return }
            report(step)
            Settings.lastAppVersionThatRunVacuum = appVersion
            DataManager.shared.vacuumDatabase()
        }
    }
}

enum AppStartupError: Error {
    /// The database file couldn't be opened.
    case databaseUnavailable(Error)
    /// A migration failed and was rolled back.
    case migrationFailed(DatabaseMigrationError)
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
