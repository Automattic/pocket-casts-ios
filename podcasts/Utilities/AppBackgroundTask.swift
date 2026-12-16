import PocketCastsUtils
import UIKit

/// A background task that ends itself when iOS runs out of background time, so the app is suspended rather than killed.
@MainActor
final class AppBackgroundTask {
    private let name: String
    private var identifier = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        self.name = name
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                FileLog.shared.addMessage("\(self.name): background time ran out before it finished")
                self.end()
            }
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
