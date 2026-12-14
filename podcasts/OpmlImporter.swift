import Foundation
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils

class OpmlImporter: Operation, @unchecked Sendable {
    private var podcastsToAdd = [String]()
    private var pollUuids = [String]()
    private var failedCount = 0

    private let opmlFileUrl: URL
    private let progressWindow: ShiftyLoadingAlert?

    private var initialPodcastCount = 0
    private var importedCount = 0

    lazy var importQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 5

        return queue
    }()

    init(opmlFile: URL, progressWindow: ShiftyLoadingAlert? = nil) {
        opmlFileUrl = opmlFile
        self.progressWindow = progressWindow

        super.init()
    }

    override func main() {
        autoreleasepool {
            Analytics.track(.opmlImportStarted)
            guard let feedUrls = try? OpmlParser.feedUrls(contentsOf: opmlFileUrl), !feedUrls.isEmpty else {
                DispatchQueue.main.sync {
                    if let progressWindow = self.progressWindow {
                        progressWindow.hideAlert(false)
                        let controller = SceneHelper.rootViewController()

                        SJUIUtils.showAlert(title: L10n.opmlImportFailedTitle, message: L10n.opmlImportFailedMessage, from: controller)
                    } else {
                        NotificationCenter.postOnMainThread(notification: Constants.Notifications.opmlImportFailed)
                    }

                    Analytics.track(.opmlImportFailed)
                }

                return
            }

            // send urls to server 100 at a time
            initialPodcastCount = feedUrls.count
            importPodcasts(urls: feedUrls)

            var amountOfTimesPolled = 0
            while amountOfTimesPolled < 20, !pollUuids.isEmpty {
                amountOfTimesPolled += 1

                let pollUuidsToSend = pollUuids
                pollUuids.removeAll()
                pollImportPodcasts(pollUuids: pollUuidsToSend)
                Thread.sleep(forTimeInterval: TimeInterval(amountOfTimesPolled))
            }

            DispatchQueue.main.async {
                if let progressWindow = self.progressWindow {
                    NavigationManager.shared.navigateTo(NavigationManager.podcastListPageKey, data: nil)
                    progressWindow.hideAlert(true)
                }

                NotificationCenter.postOnMainThread(notification: Constants.Notifications.opmlImportCompleted)

                Analytics.track(.opmlImportFinished, properties: ["count": self.initialPodcastCount, "number_parsed": self.initialPodcastCount])
            }
        }
    }

    private func importPodcasts(urls: [String]) {
        let serverCallDispatchGroup = DispatchGroup()
        urls.chunked(into: 100).forEach { chunk in
            serverCallDispatchGroup.enter()

            MainServerHandler.shared.sendOpmlChunk(feedUrls: chunk) { response in
                self.processImportPodcastsResponse(response: response, dispatchGroup: serverCallDispatchGroup)
            }

            _ = serverCallDispatchGroup.wait(timeout: .now() + 2.minutes)
        }
    }

    private func pollImportPodcasts(pollUuids: [String]) {
        let serverCallDispatchGroup = DispatchGroup()
        serverCallDispatchGroup.enter()
        MainServerHandler.shared.sendOpmlChunk(pollUuids: pollUuids) { response in
            self.processImportPodcastsResponse(response: response, dispatchGroup: serverCallDispatchGroup)
        }
        _ = serverCallDispatchGroup.wait(timeout: .now() + 2.minutes)
    }

    private func processImportPodcastsResponse(response: ImportOpmlResponse?, dispatchGroup: DispatchGroup) {
        guard let uploadResponse = response, uploadResponse.success() else {
            // since there might be multiple chunks, if this one fails, just go to the next one
            dispatchGroup.leave()
            return
        }

        // since the code below is going to be making more network requests, get this call off the URLSession delegate queue
        DispatchQueue.global().async {
            if let result = uploadResponse.result {
                self.podcastsToAdd = result.uuids ?? []
                self.pollUuids += result.pollUuids ?? []
                self.failedCount += result.failedCount

                self.addAllPendingPodcasts()
                self.podcastsToAdd.removeAll()
            }
            dispatchGroup.leave()
        }
    }

    // MARK: - Add Podcasts

    private func addAllPendingPodcasts() {
        for uuid in podcastsToAdd {
            importQueue.addOperation {
                // check to see if we already have this podcast
                let existingPodcast = DataManager.shared.findPodcast(uuid: uuid, includeUnsubscribed: true)
                if let podcast = existingPodcast {
                    if !podcast.isSubscribed() {
                        podcast.subscribed = 1
                        podcast.syncStatus = SyncStatus.notSynced.rawValue
                        DataManager.shared.save(podcast: podcast)
                    }
                    self.importedCount += 1
                    DispatchQueue.main.async {
                        guard let progressWindow = self.progressWindow else { return }
                        progressWindow.title = self.progress(imported: self.importedCount, total: self.initialPodcastCount)
                    }

                    return
                }

                // if we get here we don't have this podcast, so we need to add it
                let addGroup = DispatchGroup()
                addGroup.enter()
                ServerPodcastManager.shared.addFromUuid(podcastUuid: uuid, subscribe: true) { _ in
                    self.importedCount += 1

                    DispatchQueue.main.async {
                        guard let progressWindow = self.progressWindow else { return }
                        progressWindow.title = self.progress(imported: self.importedCount, total: self.initialPodcastCount)
                    }

                    addGroup.leave()
                }

                // wait for the add operation to return
                _ = addGroup.wait(timeout: .now() + 30.seconds)
            }
        }

        importQueue.waitUntilAllOperationsAreFinished()
    }

    func progress(imported: Int, total: Int) -> String {
        L10n.opmlImportProgressFormat(imported.localized(), total.localized())
    }
}

enum OpmlParser {
    static func feedUrls(contentsOf fileUrl: URL) throws -> [String] {
        try feedUrls(in: Data(contentsOf: fileUrl))
    }

    static func feedUrls(in data: Data) throws -> [String] {
        do {
            return try parse(data)
        } catch {
            guard let escapedData = escapingStrayAmpersands(in: data) else { throw error }
            return try parse(escapedData)
        }
    }

    private static func escapingStrayAmpersands(in data: Data) -> Data? {
        guard let text = String(data: data, encoding: .isoLatin1) else { return nil }
        let escapedText = text.replacing(#/&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9a-fA-F]+);)/#, with: "&amp;")
        guard escapedText != text else { return nil }
        return escapedText.data(using: .isoLatin1)
    }

    private static func parse(_ data: Data) throws -> [String] {
        let parser = XMLParser(data: data)
        let delegate = Delegate()
        parser.delegate = delegate
        guard parser.parse() else {
            throw delegate.error ?? parser.parserError ?? CocoaError(.fileReadCorruptFile)
        }
        return delegate.feedUrls
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var feedUrls = [String]()
        var error: Error?

        func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
            error = error ?? parseError
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            guard elementName.lowercased() == "outline", let url = attributeDict["xmlUrl"] else { return }

            let trimmedURL = url.trim()
            guard !trimmedURL.isEmpty else { return }

            feedUrls.append(trimmedURL)
        }
    }
}
