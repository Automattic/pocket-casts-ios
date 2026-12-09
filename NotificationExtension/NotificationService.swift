import UserNotifications

class NotificationService: UNNotificationServiceExtension {
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var bestAttemptContent: UNMutableNotificationContent?

    override init() {
        super.init()

        if let imagesFolder = podcastImageFolder() {
            do {
                try FileManager.default.createDirectory(atPath: imagesFolder, withIntermediateDirectories: true, attributes: nil)
            } catch {}
        }
    }

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        self.contentHandler = contentHandler
        bestAttemptContent = (request.content.mutableCopy() as? UNMutableNotificationContent)

        if let bestAttemptContent {
            if let podcastUuid = bestAttemptContent.userInfo["podcast_uuid"] as? String, let podcastImageUrl = localUrlFor(podcastUuid: podcastUuid) {
                do {
                    let attachment = try UNNotificationAttachment(identifier: podcastUuid, url: podcastImageUrl, options: nil)
                    bestAttemptContent.attachments = [attachment]
                } catch {}
            }

            contentHandler(bestAttemptContent)
        }
    }

    override func serviceExtensionTimeWillExpire() {
        if let contentHandler, let bestAttemptContent {
            contentHandler(bestAttemptContent)
        }
    }

    private func podcastImageFolder() -> String? {
        let paths = NSSearchPathForDirectoriesInDomains(.cachesDirectory, .userDomainMask, false)
        guard let cachePath = paths.first as NSString? else { return nil }

        let fullPath = cachePath.expandingTildeInPath as NSString
        return fullPath.appendingPathComponent("notif_images")
    }

    private func localUrlFor(podcastUuid: String) -> URL? {
        guard let podcastFolder = podcastImageFolder() as NSString? else { return nil }

        let imagePath = "\(podcastFolder.appendingPathComponent(podcastUuid)).jpg"
        if FileManager.default.fileExists(atPath: imagePath) {
            return URL(fileURLWithPath: imagePath)
        }

        // Hardcoded on purpose: ServerHelper.imageUrl lives in PocketCastsServer, and linking that
        // module into this extension adds its size and memory cost to a process with a tight memory limit.
        // Keep in sync with ServerHelper.imageUrl(podcastUuid:size:).
        guard let imageUrl = URL(string: "https://static.pocketcasts.com/discover/images/280/\(podcastUuid).jpg") else { return nil }

        do {
            let imageData = try Data(contentsOf: imageUrl)
            try imageData.write(to: URL(fileURLWithPath: imagePath))

            return URL(fileURLWithPath: imagePath)
        } catch {}

        return nil
    }
}
