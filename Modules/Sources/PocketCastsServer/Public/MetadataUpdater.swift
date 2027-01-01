import Foundation
import PocketCastsDataModel

public class MetadataUpdater {
    public static let shared = MetadataUpdater()

    private let dataManager: DataManager
    private let operationQueue = OperationQueue()

    public init(dataManager: DataManager = .shared) {
        self.dataManager = dataManager
        operationQueue.maxConcurrentOperationCount = 2
    }

    public func updatedMetadata(episodeUuid: String?) {
        guard let uuid = episodeUuid else { return }

        // if this episode is already in the queue, ignore it
        if let _ = taskFor(episodeUuid: uuid) { return }

        let metadataTask = MetadataTask(dataManager: dataManager)
        metadataTask.episodeUuid = uuid
        operationQueue.addOperation(metadataTask)
    }

    public func updateMetadataFrom(response: HTTPURLResponse?, episode: Episode?) {
        guard let episode, let response else { return }

        MetadataTask.updateEpisodeFrom(response: response, episode: episode, dataManager: dataManager)
    }

    private func taskFor(episodeUuid: String) -> MetadataTask? {
        if operationQueue.operationCount == 0 { return nil }

        for case let task as MetadataTask in operationQueue.operations {
            if task.episodeUuid == episodeUuid {
                return task
            }
        }

        return nil
    }
}
