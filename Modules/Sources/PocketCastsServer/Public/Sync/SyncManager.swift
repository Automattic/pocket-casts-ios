import Foundation
import PocketCastsDataModel
import PocketCastsUtils
import UIKit

public class SyncManager {
    public class func isUserLoggedIn() -> Bool {
        if let email = ServerSettings.syncingEmail(), !email.isEmpty {
            return true
        }
        return false
    }

    public class func isFirstSyncInProgress() -> Bool {
        let lastSyncStartDate = UserDefaults.standard.string(forKey: ServerConstants.UserDefaults.lastSyncStartDate)
        let lastModifiedServerDate = UserDefaults.standard.string(forKey: ServerConstants.UserDefaults.lastModifiedServerDate)

        return (lastSyncStartDate != nil && lastModifiedServerDate == nil)
    }

    public class func isRefreshInProgress() -> Bool {
        guard let lastRefreshStartDate = UserDefaults.standard.object(forKey: ServerConstants.UserDefaults.lastRefreshStartTime) as? Date else {
            return false
        }
        guard let lastRefreshEndDate = UserDefaults.standard.object(forKey: ServerConstants.UserDefaults.lastRefreshEndTime) as? Date else {
            return true
        }
        return lastRefreshStartDate.compare(lastRefreshEndDate) == .orderedDescending
    }

    /// Signs the user out
    /// - Parameter userInitiated: Whether the user initiated the sign out or not
    public class func signout(userInitiated: Bool = false) {
        FileLog.shared.addMessage("SyncManager.signout – userInitiated: \(userInitiated)")

        // Notify any listeners that the user login state will be changing
        NotificationCenter.postOnMainThread(notification: .serverUserWillBeSignedOut, userInfo: ["user_initiated": userInitiated])

        clearTokensFromKeyChain()
        FileLog.shared.addMessage("SyncManager.signout clearTokensFromKeyChain")

        ServerSettings.setSyncingEmail(email: nil)
        ServerSettings.userId = nil

        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.lastModifiedServerDate)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.upNextServerLastModified)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.historyServerLastModified)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionPaid)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionPlatform)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionExpiryDate)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionAutoRenewing)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionGiftDays)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.marketingOptInNeedsSyncKey)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.marketingOptInKey)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.audioOnlyNeedsSyncKey)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.audioOnlyKey)
        ServerSettings.resetShowWhatsNewDot()
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionGiftAcknowledgementNeedsSyncKey)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionGiftAcknowledgement)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionPodcasts)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.removeBannerAds)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.removeDiscoverAds)
        UserDefaults.standard.removeObject(forKey: ServerConstants.UserDefaults.subscriptionCreateDate)
        ServerSettings.liveAnalyticsUrl = nil

        StatsManager.shared.setSyncStatus(.notSynced)

        ServerConfig.shared.syncDelegate?.cleanupCloudOnlyFiles()
    }

    public class func clearTokensFromKeyChain() {
        KeychainHelper.removeKey(ServerConstants.Values.syncingEmailKey)
        KeychainHelper.removeKey(ServerConstants.Values.syncingPasswordKey)
        KeychainHelper.removeKey(ServerConstants.Values.syncingV2TokenKey)
        KeychainHelper.removeKey(ServerConstants.Values.refreshTokenKey)
        KeychainHelper.removeKey(ServerConstants.Values.appleAuthUserIDKey)
    }

    /// Clears the server "last modified" watermarks so the next sync is a full re-fetch,
    /// without signing the user out. Needed when the database was lost but these
    /// UserDefaults watermarks survived — otherwise the server returns "not modified"
    /// and the empty database stays empty.
    public class func clearSyncWatermarksForFullResync() {
        FileLog.shared.addMessage("SyncManager.clearSyncWatermarksForFullResync")

        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: ServerConstants.UserDefaults.lastModifiedServerDate)
        defaults.removeObject(forKey: ServerConstants.UserDefaults.lastSyncStartDate)
        defaults.removeObject(forKey: ServerConstants.UserDefaults.lastSyncTime)
        defaults.removeObject(forKey: ServerConstants.UserDefaults.historyServerLastModified)
        defaults.removeObject(forKey: ServerConstants.UserDefaults.upNextServerLastModified)
        // Drop the pending history-clear marker too, else SyncHistoryTask would re-send a
        // stale clearAll during what should be a pull-only recovery.
        defaults.removeObject(forKey: ServerConstants.UserDefaults.lastClearHistoryDate)

        ServerSettings.removeFilesLastModifiedKey()
        ServerSettings.removeFilesUsageLastModifiedKey()
    }
}

// MARK: - Sync Reason
public extension SyncManager {
    enum SyncingReason: String, Sendable {
        case accountCreated
        case login
        case replace
        case remove
        case add
    }

    /// Defines a reason why a sync is being performed
    static var syncReason: SyncManager.SyncingReason? {
        get { protectedSyncReason.value }
        set { protectedSyncReason.value = newValue }
    }

    private static let protectedSyncReason = Mutex<SyncingReason?>(nil)
}
