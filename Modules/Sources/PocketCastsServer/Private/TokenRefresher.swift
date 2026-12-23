import Foundation
import PocketCastsUtils

actor TokenRefresher {

    static let shared = TokenRefresher()

    private var refreshTask: Task<String?, Never>?

    func token(replacing rejectedToken: String?, refresh: @escaping @Sendable () async -> String?) async -> String? {
        if let refreshTask {
            return await refreshTask.value
        }

        if let storedToken = ServerSettings.syncingV2Token, storedToken != rejectedToken {
            return storedToken
        }

        KeychainHelper.removeKey(ServerConstants.Values.syncingV2TokenKey)
        FileLog.shared.addMessage("TokenRefresher: Requesting a new token")

        let task = Task { await refresh() }
        refreshTask = task
        let token = await task.value
        refreshTask = nil
        return token
    }
}
