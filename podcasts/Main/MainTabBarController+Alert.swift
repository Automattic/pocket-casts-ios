import PocketCastsDataModel
import UIKit

extension MainTabBarController {
    /// Shows the database migration loader on libraries with more than 100 podcasts, and returns once it is on screen.
    /// Returns `nil` without showing it for smaller libraries, or when something else is already presented.
    func presentLoader() async -> ShiftyLoadingAlert? {
        let podcastCount = await Task.detached(priority: .background) {
            DataManager.shared.podcastCount()
        }.value
        guard podcastCount > 100, presentedViewController == nil else {
            return nil
        }

        let loader = ShiftyLoadingAlert(title: L10n.databaseMigration)
        await loader.show(on: self, hasProgress: false)
        return loader
    }
}
