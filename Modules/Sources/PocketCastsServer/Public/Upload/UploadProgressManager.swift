import PocketCastsDataModel
import PocketCastsUtils
import UIKit

public final class UploadProgressManager: NSObject, Sendable {
    private struct State {
        var progressItems = [String: UploadProgress]()
        var lastUiUpdateTime = Date.distantPast
    }

    private let state = Mutex(State())

    public func progress(forEpisodeUuid uuid: String) -> UploadProgress? {
        state.withLock { state in
            state.progressItems[uuid]
        }
    }

    public func hasProgress(forUserEpisodeUuid uuid: String) -> Bool {
        state.withLock { state in
            state.progressItems[uuid] != nil
        }
    }

    public func updateProgress(forEpisodeUuid uuid: String, totalBytesSent: Int64, totalBytesExpected: Int64) {
        let shouldNotify = state.withLock { state in
            var progressItem = state.progressItems[uuid] ?? UploadProgress()
            progressItem.totalToUpload = totalBytesExpected
            progressItem.uploadedSoFar = totalBytesSent
            state.progressItems[uuid] = progressItem

            // throttle updates to once every 1s so we don't flood the UI thread
            guard state.lastUiUpdateTime.timeIntervalSinceNow < -1 else { return false }
            state.lastUiUpdateTime = Date()
            return true
        }

        if shouldNotify {
            NotificationCenter.default.post(name: ServerNotifications.userEpisodeUploadProgress, object: nil)
        }
    }

    public func updateStatus(forEpisodeUuid uuid: String, status: UploadStatus) {
        state.withLock { state in
            var progressItem = state.progressItems[uuid] ?? UploadProgress()
            progressItem.status = status
            state.progressItems[uuid] = progressItem
        }
    }

    public func removeProgress(forEpisodeUuid uuid: String) {
        state.withLock { state in
            state.progressItems[uuid] = nil
        }
    }
}
