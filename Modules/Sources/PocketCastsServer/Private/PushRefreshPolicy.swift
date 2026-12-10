import Foundation
import PocketCastsDataModel
import PocketCastsUtils

/// Decides whether a push is worth refreshing the whole library for.
struct PushRefreshPolicy {
    private static let gapPerSecondOfRefresh: TimeInterval = 15
    private static let maxGap = 10.minutes

    var defaults: UserDefaults = .standard
    var now: () -> Date = { Date() }
    var hasEpisode: (String) -> Bool = { DataManager.shared.findEpisode(uuid: $0) != nil }

    func isRefreshNeeded(forEpisode uuid: String?) -> Bool {
        if FeatureFlag.skipPushRefreshForSavedEpisodes.enabled, let uuid, hasEpisode(uuid) {
            FileLog.shared.addMessage("Refresh - Skipped for a notification, episode \(uuid) is already saved")
            return false
        }

        if FeatureFlag.throttlePushRefreshes.enabled, let finishDate = defaults.object(forKey: ServerConstants.UserDefaults.lastLibraryRefreshFinishDate) as? Date {
            let duration = defaults.double(forKey: ServerConstants.UserDefaults.lastLibraryRefreshDuration)
            let gap = min(duration * Self.gapPerSecondOfRefresh, Self.maxGap)
            let elapsed = now().timeIntervalSince(finishDate)
            if elapsed >= 0, elapsed < gap {
                FileLog.shared.addMessage("Refresh - Skipped for a notification, the last one finished \(Int(elapsed))s ago and the gap is \(Int(gap))s")
                return false
            }
        }

        return true
    }

    func recordRefresh(startedAt startDate: Date) {
        let finishDate = now()
        defaults.set(finishDate, forKey: ServerConstants.UserDefaults.lastLibraryRefreshFinishDate)
        defaults.set(finishDate.timeIntervalSince(startDate), forKey: ServerConstants.UserDefaults.lastLibraryRefreshDuration)
    }
}
