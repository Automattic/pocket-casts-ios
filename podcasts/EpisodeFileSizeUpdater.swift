import AVFoundation
import Foundation
import PocketCastsDataModel
import PocketCastsUtils

class EpisodeFileSizeUpdater {
    class func updateEpisodeDuration(episode: BaseEpisode) {
        let fileLocation = episode.pathToDownloadedFile(pathFinder: DownloadManager.shared)
        let url = URL(fileURLWithPath: fileLocation)
        let options: [String: Any]? = FeatureFlag.preciseDownloadedEpisodeDuration.enabled ? [AVURLAssetPreferPreciseDurationAndTimingKey: true] : nil
        let asset = AVURLAsset(url: url, options: options)

        Task {
            let duration: CMTime
            do {
                duration = try await asset.load(.duration)
            } catch {
                FileLog.shared.addMessage("EpisodeFileSizeUpdater: failed to load duration for episode \(episode.uuid): \(error)")
                return
            }

            let calculatedDuration = CMTimeGetSeconds(duration)
            guard calculatedDuration.isFinite else { return }
            if calculatedDuration < 10 || calculatedDuration > 36000 { return } // duration is too short or too long to be a podcast eg: less than 10 seconds or more than 10 hours

            let currentDuration = episode.duration
            if Int(currentDuration) == Int(calculatedDuration) { return } // we already have the correct duration

            var syncChanges = true
            if abs(currentDuration - calculatedDuration) < 30 {
                // only a minor change so just update the db but don't bother syncing
                syncChanges = false
            }

            DataManager.shared.saveEpisode(duration: calculatedDuration, episode: episode, updateSyncFlag: syncChanges)
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodeDurationChanged, object: episode.uuid)
        }
    }
}
