import Foundation
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils

extension DownloadManager: URLSessionDelegate, URLSessionDownloadDelegate {
    // things smaller than 10kbs are not episodes, way too small and something has gone wrong
    static let badEpisodeSize = 10 * 1024

    // things smaller than 150kb are suspect, probably text, xml or html error pages
    private static let suspectEpisodeSize = 150 * 1024

    // make sure to call the completion handler on the main queue, otherwise it will crash
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
#if os(watchOS)
        guard session.configuration.identifier == DownloadManager.cellBackgroundSessionId else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self, let task = pendingWatchBackgroundTask else { return }

            pendingWatchBackgroundTask = nil
            task.setTaskCompletedWithSnapshot(true)
        }
#elseif APPCLIP || os(tvOS)
        //TODO: Check this and see whether anything should be done
#else
        DispatchQueue.main.async { [weak self] in
            guard let self, let appDelegate = appDelegate(), let backgroundHandler = appDelegate.backgroundSessionCompletionHandler else { return }

            appDelegate.backgroundSessionCompletionHandler = nil
            backgroundHandler()
        }
#endif
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let downloadingEpisode = episode(for: downloadTask, forceReload: false) else { return }

        let downloadingToStream = downloadingEpisode.autoDownloadStatus == AutoDownloadStatus.playerDownloadedForStreaming.rawValue
        if !downloadingToStream {
            progressManager.updateProgress(forEpisodeUuid: downloadingEpisode.uuid, totalBytesWritten: totalBytesWritten, totalBytesExpected: totalBytesExpectedToWrite)
        }

        // If our download status or downloadTaskId are incorrect, then we should update these
        if !downloadingEpisode.downloading() || downloadingEpisode.downloadTaskId == nil {
            if let httpResponse = downloadTask.response as? HTTPURLResponse, let episode = downloadingEpisode as? Episode {
                MetadataUpdater.shared.updateMetadataFrom(response: httpResponse, episode: episode)
            }

            if !downloadingToStream {
                // Reuse our downloadTaskID if we have one, otherwise let the method set a default based on the episode
                if let downloadTaskId = downloadingEpisode.downloadTaskId {
                    dataManager.saveEpisode(downloadStatus: .downloading, sizeInBytes: totalBytesExpectedToWrite, downloadTaskId: downloadTaskId, episode: downloadingEpisode)
                } else {
                    dataManager.saveEpisode(downloadStatus: .downloading, sizeInBytes: totalBytesExpectedToWrite, episode: downloadingEpisode)
                }
                progressManager.updateStatus(forEpisodeUuid: downloadingEpisode.uuid, status: .downloading)
            }
        }
    }

    func reportProgress(episodeUUID: String, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let downloadingEpisode = tracking.withLock({ $0.downloadingEpisodesCache[episodeUUID] }) else {
            return
        }

        let downloadingToStream = downloadingEpisode.autoDownloadStatus == AutoDownloadStatus.playerDownloadedForStreaming.rawValue
        guard !downloadingToStream else {
            return
        }

        progressManager.updateProgress(forEpisodeUuid: downloadingEpisode.uuid, totalBytesWritten: totalBytesWritten, totalBytesExpected: totalBytesExpectedToWrite)

        // If our download status or downloadTaskId are incorrect, then we should update these
        if !downloadingEpisode.downloading() || downloadingEpisode.downloadTaskId == nil {
            dataManager.saveEpisode(downloadStatus: .downloading, sizeInBytes: totalBytesExpectedToWrite, episode: downloadingEpisode)
            progressManager.updateStatus(forEpisodeUuid: downloadingEpisode.uuid, status: .downloading)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let downloadTask = task as? URLSessionDownloadTask else { return }

        guard let error = error as NSError? else {
            tracking.withLock { $0.downloadAttempts[downloadTask] = nil }
            return
        }

        // Check for downloads that were cancelled
        guard let episode = episode(for: downloadTask, forceReload: true) else {
            tracking.withLock { $0.downloadAttempts[downloadTask] = nil }
            return
        }

        // Stream-and-cache cancels a queued download when it takes the episode over to play it, and keeps its own
        // entry under the same key: leave it and the progress alone, or the stream's progress stops showing.
        // Check and clear under one lock, so the stream can't register in between and lose its entry.
        let streamTookOver = tracking.withLock { state in
            state.downloadAttempts[downloadTask] = nil
            guard state.downloadAndStreamEpisodes[episode.uuid] == nil else { return true }
            state.downloadingEpisodesCache[episode.downloadTaskId ?? episode.uuid] = nil
            return false
        }
        if streamTookOver {
            FileLog.shared.addMessage("DownloadManager: Ignoring the end of a download stream-and-cache took over for episode \(episode.displayableTitle), error code: \(error.code)")
            return
        }

        removeEpisodeFromCache(episode)

        let sessionType = session === wifiOnlyBackgroundSession ? "wifi-only" : (session === cellularBackgroundSession ? "cellular" : "foreground")
        let isOnUnexpensiveConnection = NetworkUtils.shared.isConnectedToUnexpensiveConnection()
        let networkDescription = isOnUnexpensiveConnection ? "unexpensive" : "expensive"

        switch error.code {
        case NSURLErrorCancelled:
            let reason = error.userInfo[NSURLErrorBackgroundTaskCancelledReasonKey] as? Int
            FileLog.shared.addMessage("DownloadManager: Download cancelled for episode \(episode.displayableTitle), session: \(sessionType), network: \(networkDescription), reason: \(reason ?? -1)")

            if !episode.downloadFailed() {
                // we already handled this error, since we failed the download ourselves
                switch reason {
                case NSURLErrorCancelledReasonUserForceQuitApplication, NSURLErrorCancelledReasonInsufficientSystemResources:
                    let downloadStatus: DownloadStatus = session === wifiOnlyBackgroundSession ? .waitingForWifi : .queued
                    dataManager.saveEpisode(downloadStatus: downloadStatus, downloadTaskId: nil, episode: episode)
                default:
                    ()
                }
            } else {
                // this download was cancelled by us so it should have been due to user cancellation
                dataManager.saveEpisode(downloadStatus: .notDownloaded, downloadTaskId: nil, episode: episode)
            }

            return
        case NSURLErrorTimedOut:
            FileLog.shared.addMessage("DownloadManager: Download timed out for episode \(episode.displayableTitle), session: \(sessionType), network: \(networkDescription)")
        case NSURLErrorCannotConnectToHost:
            FileLog.shared.addMessage("DownloadManager: Cannot connect to host for episode \(episode.displayableTitle), session: \(sessionType), network: \(networkDescription)")
        case NSURLErrorNotConnectedToInternet:
            FileLog.shared.addMessage("DownloadManager: Not connected to internet for episode \(episode.displayableTitle), session: \(sessionType)")
        default:
            FileLog.shared.addMessage("DownloadManager: Download error for episode \(episode.displayableTitle), session: \(sessionType), network: \(networkDescription), error code: \(error.code), description: \(error.localizedDescription)")
        }

        dataManager.saveEpisode(downloadStatus: .downloadFailed, downloadError: error.localizedDescription, downloadTaskId: nil, episode: episode)

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodeDownloadStatusChanged, object: episode.uuid)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let episode = episode(for: downloadTask, forceReload: true) else {
            tracking.withLock { $0.downloadAttempts[downloadTask] = nil }
            return
        }

        removeEpisodeFromCache(episode)
        guard let response = downloadTask.response as? HTTPURLResponse else {
            // invalid download since we can't check things like the status code and headers if it's not a HTTPURLResponse
            markEpisode(episode, asFailedWithMessage: L10n.downloadFailed, reason: .badResponse)
            tracking.withLock { $0.downloadAttempts[downloadTask] = nil }
            return
        }

        if response.statusCode >= 400, response.statusCode < 600 {
            if shouldRetryWithoutUserAgent(task: downloadTask), FeatureFlag.retryWithoutUserAgent.enabled {
                FileLog.shared.addMessage("DownloadManager: Retrying download without User-Agent for episode: \(episode.uuid), status code: \(response.statusCode)")
                Task {
                    await retryDownloadWithoutUserAgent(episode: episode)
                }
                return
            }
            tracking.withLock { $0.downloadAttempts[downloadTask] = nil }
            let message: String
            if response.statusCode == ServerConstants.HttpConstants.notFound {
                message = L10n.downloadErrorContactAuthorVersion2
            } else {
                message = L10n.downloadErrorStatusCode(HTTPURLResponse.localizedString(forStatusCode: response.statusCode))
            }

            // invalid download
            markEpisode(episode, asFailedWithMessage: message, reason: .statusCode(response.statusCode))
            return
        }
        tracking.withLock { $0.downloadAttempts[downloadTask] = nil }
        let responseContentType = response.allHeaderFields[ServerConstants.HttpHeaders.contentType] as? String
        processEpisode(episode, downloadedFile: location, reportedContentType: responseContentType, copyFile: false)
    }

    func processEpisode(_ episode: BaseEpisode, downloadedFile location: URL, reportedContentType: String?, copyFile: Bool) {
        let content = MimetypeHelper.content(ofFileAt: location)
        if case let .media(contentType) = content, contentType != episode.contentType {
            DataManager.shared.saveEpisode(contentType: contentType, episode: episode)
        }

        let fileSize = FileManager.default.fileSize(of: location) ?? 0
        guard isEpisodeFileValid(isText: content == .text, fileSize: fileSize) else {
            markEpisode(episode, asFailedWithMessage: L10n.downloadErrorContactAuthorVersion2, reason: .suspiciousContent(fileSize))
            if !copyFile {
                StorageManager.removeItem(at: location)
            }
            return
        }

        let autoDownloadStatus = AutoDownloadStatus(rawValue: episode.autoDownloadStatus)!
        let destinationPath = autoDownloadStatus == .playerDownloadedForStreaming ? streamingBufferPath(for: episode) : path(for: episode)
        let destinationUrl = URL(fileURLWithPath: destinationPath)

        do {
            if copyFile {
                try StorageManager.copyItem(at: location, to: destinationUrl, options: [.overwriteExisting])
            } else {
                try StorageManager.moveItem(at: location, to: destinationUrl, options: [.overwriteExisting])
            }

            let newDownloadStatus: DownloadStatus = autoDownloadStatus == .playerDownloadedForStreaming ? .downloadedForStreaming : .downloaded
            dataManager.saveEpisode(downloadStatus: newDownloadStatus, sizeInBytes: fileSize, downloadTaskId: nil, episode: episode)
            dataManager.saveEpisode(downloadStatus: newDownloadStatus, lastDownloadAttemptDate: Date.now, autoDownloadStatus: autoDownloadStatus, episode: episode)
            EpisodeFileSizeUpdater.updateEpisodeDuration(episode: episode)
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodeDownloaded, object: episode.uuid)
        } catch {
            if !copyFile {
                // Lets try remove the file so we don't have a pending file on the tmp folder
                StorageManager.removeItem(at: location)
            }
            FileLog.shared.addMessage("DownloadManager: Failed to copy downloaded file from location: \(location.absoluteString) to destination:  \(destinationPath) error: \(error)")
            markEpisode(episode, asFailedWithMessage: L10n.downloadErrorNotEnoughSpace, reason: .badResponse)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let downloadTask = task as? URLSessionDownloadTask,
              let episode = episode(for: downloadTask, forceReload: false) else {
            return
        }

        // Track network data usage
        if FeatureFlag.trackNetworkDataUsage.enabled {
            let bytesReceived = task.countOfBytesReceived
            let connectionType = NetworkDataUsageManager.connectionType(from: metrics)

            if bytesReceived > 0 {
                let autoDownloadStatus = AutoDownloadStatus(rawValue: episode.autoDownloadStatus)
                let operationType: NetworkDataUsageManager.OperationType
                switch autoDownloadStatus {
                case .playerDownloadedForStreaming:
                    operationType = .stream
                default:
                    operationType = .download
                }

                let sessionType: NetworkDataUsageManager.SessionType =
                    session === wifiOnlyBackgroundSession ? .background :
                    (session === cellularBackgroundSession ? .background : .foreground)

                let bytesDownloaded = operationType != .stream ? bytesReceived : 0
                let bytesStreamed = operationType == .stream ? bytesReceived : 0

                dataManager.networkDataUsageManager.add(
                    episodeUuid: episode.uuid,
                    podcastUuid: episode.parentIdentifier,
                    bytesDownloaded: bytesDownloaded,
                    bytesStreamed: bytesStreamed,
                    operationType: operationType,
                    connectionType: connectionType,
                    sessionType: sessionType
                )
            }
        }

        let taskFailure = tracking.withLock {
            // The entry belongs to stream-and-cache if it took the episode over from this task
            if $0.downloadAndStreamEpisodes[episode.uuid] == nil {
                $0.downloadingEpisodesCache[episode.downloadTaskId ?? episode.uuid] = nil
            }
            return $0.taskFailure.removeValue(forKey: episode.uuid)
        }
        if let failure = taskFailure ?? failureReason(for: task.error) {
            logDownload(episode, failure: failure, metrics: metrics, session: session)
        }
    }

    private func episode(for task: URLSessionDownloadTask, forceReload: Bool) -> BaseEpisode? {
        guard let taskDescription = task.taskDescription else { return nil }

        if !forceReload {
            if let episode = tracking.withLock({ $0.downloadingEpisodesCache[taskDescription] }) {
                return episode
            }
        }

        let episode = dataManager.findBaseEpisode(downloadTaskId: taskDescription)
        if let episode {
            tracking.withLock { $0.downloadingEpisodesCache[taskDescription] = episode }
        }

        return episode
    }

    enum FailureReason: Error {
        case badResponse
        case statusCode(Int)
        case suspiciousContent(Int64)
        case notEnoughSpace
        case connectionTimeout
        case unknownHost
        case malformedHost
        case unknown(NSError)

        var localizedDescription: String {
            switch self {
            case .badResponse:
                return "bad_response"
            case .statusCode:
                return "status_code"
            case .suspiciousContent:
                return "suspicious_content"
            case .notEnoughSpace:
                return "not_enough_storage"
            case .connectionTimeout:
                return "connection_timeout"
            case .unknownHost:
                return "unknown_host"
            case .malformedHost:
                return "malformed_host"
            case .unknown:
                return "unknown"
            }
        }
    }

    func isEpisodeFileValid(isText: Bool, fileSize: Int64) -> Bool {
        // basic sanity checks to make sure the file looks big enough and it isn't text
        if fileSize < DownloadManager.badEpisodeSize || (fileSize < DownloadManager.suspectEpisodeSize && isText) {
            return false
        }

        return true
    }

    private func markEpisode(_ episode: BaseEpisode, asFailedWithMessage message: String, reason: FailureReason) {
        removeEpisodeFromCache(episode)

        dataManager.saveEpisode(downloadStatus: .downloadFailed, downloadError: message, downloadTaskId: nil, episode: episode)
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodeDownloadStatusChanged, object: episode.uuid)

        tracking.withLock { $0.taskFailure[episode.uuid] = reason }
    }

    private func failureReason(for error: Error?) -> FailureReason? {
        switch (error as NSError?)?.code {
        case NSURLErrorTimedOut:
            return .connectionTimeout
        case NSURLErrorCannotConnectToHost:
            return .unknownHost
        default:
            return nil
        }
    }

    private func shouldRetryWithoutUserAgent(task: URLSessionDownloadTask) -> Bool {
        guard let attempt = tracking.withLock({ $0.downloadAttempts[task] }) else { return true }
        return !attempt.hasRetriedWithoutUserAgent
    }

    private func retryDownloadWithoutUserAgent(episode: BaseEpisode) async {
        guard let downloadUrl = episode.downloadUrl else {
            FileLog.shared.addMessage("DownloadManager: Cannot retry download without User-Agent: no download URL for episode \(episode.uuid)")
            return
        }

        FileLog.shared.addMessage("DownloadManager: Retrying download without User-Agent for episode: \(episode.uuid) at URL: \(downloadUrl)")

        let autoDownloadStatus = AutoDownloadStatus(rawValue: episode.autoDownloadStatus) ?? .notSpecified

        await performDownload(episode: episode, url: downloadUrl, previousDownloadFailed: true, fireNotification: true, autoDownloadStatus: autoDownloadStatus, retryWithoutUserAgent: true)
    }
}
