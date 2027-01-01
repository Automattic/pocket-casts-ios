import Foundation
import PocketCastsServer
import PocketCastsUtils

class SharedItemImporter: Operation, @unchecked Sendable {
    private var urlToImport: String
    private let completion: @MainActor (IncomingShareItem?) -> Void

    private lazy var dispatchGroup: DispatchGroup = {
        let dispatchGroup = DispatchGroup()

        return dispatchGroup
    }()

    init(strippedUrl: String, completion: @escaping @MainActor (IncomingShareItem?) -> Void) {
        urlToImport = strippedUrl
        self.completion = completion
    }

    override func main() {
        autoreleasepool {
            dispatchGroup.enter()
            MainServerHandler.shared.lookupShareLink(sharePath: urlToImport) { [weak self] listResponse in
                guard let listResponse, listResponse.success() else {
                    self?.sendResponse()
                    return
                }

                let incomingItem = IncomingShareItem()
                if let podcast = listResponse.result?.podcast {
                    incomingItem.podcastHeader = PodcastHeader(sharedPodcast: podcast)
                }
                incomingItem.fromTime = listResponse.result?.time
                if let episode = listResponse.result?.episode {
                    incomingItem.episodeHeader = EpisodeHeader(refreshEpisode: episode)
                }

                self?.sendResponse(item: incomingItem)
            }

            _ = dispatchGroup.wait(timeout: .now() + 30.seconds)
        }
    }

    private func sendResponse(item: IncomingShareItem? = nil) {
        MainActor.runOrDispatch { [completion] in
            completion(item)
        }
        dispatchGroup.leave()
    }
}
