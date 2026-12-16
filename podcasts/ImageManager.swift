import Foundation
import ImageIO
import UIKit
import Kingfisher
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import SJUtils

class ImageManager {
    static let shared = ImageManager()

    /// The longest side, in pixels, of artwork the app decodes: the biggest podcast artwork size the server has.
    static let maxArtworkPixelSize = 960

    /// Kingfisher's `DefaultImageProcessor`, except that an image larger than `maxPixelSize` is
    /// downsampled while it's decoded, so its full-size bitmap is never created.
    ///
    /// Its identifier is the default processor's empty one, so images keep the cache keys they had.
    struct SizeLimitedImageProcessor: ImageProcessor {
        let identifier = ""
        let maxPixelSize: Int

        func process(item: ImageProcessItem, options: KingfisherParsedOptionsInfo) -> UIImage? {
            switch item {
            case .image:
                return DefaultImageProcessor.default.process(item: item, options: options)
            case .data(let data):
                return ImageManager.image(with: data, maxPixelSize: maxPixelSize, options: options)
            }
        }
    }

    /// Decodes cached images the way `SizeLimitedImageProcessor` does.
    ///
    /// With `preferCacheOriginalData`, it writes the downloaded bytes to the disk cache as they are,
    /// instead of re-encoding the decoded image (a JPEG at quality 1.0, which costs CPU and is larger
    /// than the download), unless the downloaded image is larger than `maxPixelSize`.
    ///
    /// Not a plain `DefaultCacheSerializer` with `preferCacheOriginalData`:
    /// that one also reports `originalDataUsed == true`, and Kingfisher then
    /// re-runs the processor on every cache hit on its processing queue,
    /// including memory hits. That pass does nothing useful here, but it makes
    /// memory hits asynchronous: reused cells show the placeholder for a frame
    /// before the cached artwork. This serializer keeps the protocol's default
    /// `originalDataUsed` of `false`.
    struct SizeLimitedCacheSerializer: CacheSerializer {
        let maxPixelSize: Int
        var preferCacheOriginalData = false

        func data(with image: UIImage, original: Data?) -> Data? {
            var serializer = DefaultCacheSerializer()
            if preferCacheOriginalData, let original, !ImageManager.isImage(original, largerThan: maxPixelSize) {
                serializer.preferCacheOriginalData = true
            }
            return serializer.data(with: image, original: original)
        }

        func image(with data: Data, options: KingfisherParsedOptionsInfo) -> UIImage? {
            ImageManager.image(with: data, maxPixelSize: maxPixelSize, options: options)
        }
    }

    static let artworkProcessor = SizeLimitedImageProcessor(maxPixelSize: maxArtworkPixelSize)

    static let originalDataSerializer: CacheSerializer = SizeLimitedCacheSerializer(maxPixelSize: maxArtworkPixelSize, preferCacheOriginalData: true)

    /// Decodes `data`, downsampled to `maxPixelSize` on its longest side if it's larger.
    ///
    /// ImageIO decodes straight to the smaller size, so the full-size bitmap is never created.
    /// Images that fit are decoded the way Kingfisher's `DefaultImageProcessor` decodes them.
    static func image(with data: Data, maxPixelSize: Int, options: KingfisherParsedOptionsInfo = .init(nil)) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let pixelSize = pixelSize(of: source),
              max(pixelSize.width, pixelSize.height) > maxPixelSize else {
            return DefaultImageProcessor.default.process(item: .data(data), options: options)
        }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: options.scaleFactor, orientation: .up)
    }

    static func isImage(_ data: Data, largerThan maxPixelSize: Int) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let pixelSize = pixelSize(of: source) else {
            return false
        }
        return max(pixelSize.width, pixelSize.height) > maxPixelSize
    }

    private static func pixelSize(of source: CGImageSource) -> (width: Int, height: Int)? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            return nil
        }
        return (width, height)
    }

    /// Decoded images for every image cache in the app. Each cache keeps its own disk storage.
    static let memoryStorage = MemoryStorage.Backend<UIImage>(config: .init(totalCostLimit: memoryCostLimit))

    private static var memoryCostLimit: Int {
        let physicalMemory = ProcessInfo.processInfo.physicalMemory
        let ratio = physicalMemory <= UInt64(512.megabytes) ? 0.1 : 0.2
        return min(Int(Double(physicalMemory) * ratio), 256.megabytes)
    }

    /// Creates an image cache that stores images on disk under `name` and in the shared memory storage.
    static func makeCache(name: String, directory: URL? = nil) -> ImageCache {
        do {
            let diskStorage = try DiskStorage.Backend<Data>(config: .init(name: name, sizeLimit: 0, directory: directory))
            return ImageCache(memoryStorage: memoryStorage, diskStorage: diskStorage)
        } catch {
            FileLog.shared.addMessage("ImageManager: failed to create the \(name) disk cache: \(error)")
            return ImageCache(name: name)
        }
    }

    // search image cache, we limit this to 10MBs
    private var searchImageCache = ImageManager.makeCache(name: "generalImageCache")

    // subscribed image cache, these we want to store for a longer period of time
    lazy var subscribedPodcastsCache: ImageCache = {
        #if os(tvOS)
        let path = ((NSSearchPathForDirectoriesInDomains(.cachesDirectory, .userDomainMask, true).last ?? NSTemporaryDirectory()) as NSString).appendingPathComponent("artworkv3")
        #else
        let path = (NSHomeDirectory() as NSString).appendingPathComponent("Documents/artworkv3")
        #endif
        let url = URL(fileURLWithPath: path)
        let cache = ImageManager.makeCache(name: "subscribedPodcastsCache", directory: url)
        Self.excludeFromBackup(url)
        #if os(tvOS)
        cache.diskStorage.config.sizeLimit = UInt(200.megabytes)
        #else
        cache.diskStorage.config.sizeLimit = UInt(400.megabytes)
        #endif
        cache.diskStorage.config.expiration = .days(365) // cache artwork for a full year, so that users don't have their artwork disappeared
        return cache
    }()

    // missing images being fetched by `fetchMissingImage`, and when recent fetches failed
    private struct MissingImageFetches {
        var inFlight = Set<String>()
        var failedAt = [String: Date]()
    }

    private let missingImageFetches = Mutex(MissingImageFetches())

    /// How long to wait before fetching a missing image again after a failed attempt
    private static let missingImageRetryInterval: TimeInterval = 5.minutes

    // user episode image cache
    private var userEpisodeCache = ImageManager.makeCache(name: "userEpisodeImageCache")

    // Discover Cache
    let discoverCache = ImageManager.makeCache(name: "discoverCache")

    // cache for discover video thumbnails cache
    private var discoverVideoThumbnailCache: ImageCache = {
        let cache = ImageManager.makeCache(name: "discoverVideoThumbnailCache")
        cache.diskStorage.config.expiration = .days(10)
        cache.diskStorage.config.sizeLimit = UInt(50.megabytes)
        return cache
    }()

    public var biggestPodcastImageSize: Int {
        availablePodcastImageSizes.max()!
    }

    private let availablePodcastImageSizes = [130, 210, 280, 340, 400, 420, 680, 960]

    // we store failed embed lookups in memory, just to stop us constantly parsing a file with no artwork for artwork
    private var failedEmbeddedLookups = [] as [String]

    init() {
        searchImageCache.diskStorage.config.sizeLimit = UInt(10.megabytes)

        userEpisodeCache.diskStorage.config.sizeLimit = UInt(10.megabytes)
        userEpisodeCache.diskStorage.config.expiration = .days(365)

        discoverCache.diskStorage.config.expiration = .days(10)
        discoverCache.diskStorage.config.sizeLimit = UInt(50.megabytes)

        NotificationCenter.default.addObserver(self, selector: #selector(podcastAddedNotification(notification:)), name: Constants.Notifications.podcastAdded, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Discover Images

    func loadDiscoverImage(imageUrl: String, imageView: UIImageView, placeholderSize: PodcastThumbnailSize? = nil) {
        if let url = URL(string: imageUrl) {
            let image = (placeholderSize == nil) ? nil : placeHolderImage(placeholderSize!)
            let processor = DefaultImageProcessor.default
            imageView.kf.setImage(with: url, placeholder: image, options: [.processor(processor), .targetCache(discoverCache), .transition(.fade(Constants.Animation.defaultAnimationTime))])
        }
    }

    func retrieveDiscoverImage(imageUrl: String, completionHandler: @escaping ((UIImage?) -> Void)) {
        let cache = discoverCache
        cache.retrieveImage(forKey: imageUrl) { result in
            do {
                let image = try result.get().image
                completionHandler(image)

                if let url = URL(string: imageUrl), image == nil {
                    // if we don't have the image, tell the system to try and cache it
                    let prefetcher = ImagePrefetcher(urls: [url], options: [.targetCache(self.discoverCache)])
                    prefetcher.start()
                }
            } catch {
                completionHandler(nil)
            }
        }
    }

    // MARK: - Discover Thumbnail Images

    func storeDiscoverVideoThumbnail(for imageUrl: String, image: UIImage) async -> Bool {
        await withCheckedContinuation { continuation in
            self.store(image, forKey: imageUrl, in: self.discoverVideoThumbnailCache) { didStoreToDisk in
                continuation.resume(returning: didStoreToDisk)
            }
        }
    }

    func retrieveDiscoverVideoThumbnail(imageUrl: String) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let cache = discoverVideoThumbnailCache
            cache.retrieveImage(forKey: imageUrl) { result in
                do {
                    let image = try result.get().image
                    continuation.resume(returning: image)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Other images

    func loadSearchImage(imageUrl: String, imageView: UIImageView, placeholderSize: PodcastThumbnailSize) {
        if let url = URL(string: imageUrl) {
            let image = placeHolderImage(placeholderSize)
            let processor = DefaultImageProcessor.default
            imageView.kf.setImage(with: url, placeholder: image, options: [.processor(processor), .targetCache(searchImageCache), .transition(.fade(Constants.Animation.defaultAnimationTime))])
        }
    }

    // MARK: - Subscribed Podcast Images

    func loadImage(podcastUuid: String, imageView: UIImageView, size: PodcastThumbnailSize, showPlaceHolder: Bool) {
        let url = podcastUrl(imageSize: size, uuid: podcastUuid)
        let placeholderImage = showPlaceHolder ? placeHolderImage(size) : nil
        imageView.kf.setImage(with: url, placeholder: placeholderImage, options: podcastImageOptions)
    }

    func prefetchImage(podcastUuid: String, size: PodcastThumbnailSize) {
        let url = podcastUrl(imageSize: size, uuid: podcastUuid)
        KingfisherManager.shared.retrieveImage(with: url, options: podcastImageOptions, completionHandler: nil)
    }

    private var userEpisodeImageOptions: KingfisherOptionsInfo {
        [.targetCache(userEpisodeCache), .processor(Self.artworkProcessor), .cacheSerializer(Self.originalDataSerializer)]
    }

    var podcastImageOptions: KingfisherOptionsInfo {
        [.targetCache(subscribedPodcastsCache), .processor(Self.artworkProcessor), .cacheSerializer(Self.originalDataSerializer), .backgroundDecode]
    }

    func loadImage(episode: BaseEpisode, imageView: UIImageView, size: PodcastThumbnailSize) {
        if loadEmbeddedImageIfRequired(in: episode, into: imageView) {
            return
        }

        // if that doesn't work, or they haven't opted in, load the podcast artwork instead
        if let userEpisode = episode as? UserEpisode {
            loadUserEpisodeImage(uuid: userEpisode.uuid, imageView: imageView, size: size, completionHandler: nil)
        } else {
            let url = podcastUrl(imageSize: size, uuid: episode.parentIdentifier())
            // for larger images, avoid really obvious reload flashes by keeping whatever image is there currently while loading a new one
            let placeholder = (imageView.image != nil && size == .page) ? imageView.image : placeHolderImage(size)
            imageView.kf.setImage(with: url, placeholder: placeholder, options: podcastImageOptions + [.transition(.fade(Constants.Animation.defaultAnimationTime))], progressBlock: nil) { [weak self] result in
                switch result {
                case .failure:
                    if size == .page {
                        imageView.image = self?.placeHolderImage(size)
                    }
                default: break
                }
            }
        }
    }

    func hasCachedImage(for uuid: String, size: PodcastThumbnailSize) -> Bool {
        let url = podcastUrl(imageSize: size, uuid: uuid)
        return subscribedPodcastsCache.isCached(forKey: url.absoluteString)
    }

    func cachedImageFor(podcastUuid: String, size: PodcastThumbnailSize) -> UIImage? {
        let url = podcastUrl(imageSize: size, uuid: podcastUuid)

        return retrieveImageFromCache(url: url, cache: subscribedPodcastsCache, options: podcastImageOptions, fetchIfMissing: true)
    }

    func cachedImageForUserEpisode(episode: UserEpisode, size: PodcastThumbnailSize) -> UIImage? {
        let url = episode.urlForImage()

        return retrieveImageFromCache(url: url, cache: userEpisodeCache, options: userEpisodeImageOptions, fetchIfMissing: true)
    }

    private func retrieveImageFromCache(url: URL, cache: ImageCache, options: KingfisherOptionsInfo, fetchIfMissing: Bool) -> UIImage? {
        let key = url.cacheKey

        if let image = cache.retrieveImageInMemoryCache(forKey: key) { return image }

        if !cache.diskStorage.isCached(forKey: key) {
            if fetchIfMissing {
                fetchMissingImage(url: url, options: options)
            }

            return nil
        }

        do {
            let data = try Data(contentsOf: cache.diskStorage.cacheFileURL(forKey: key))
            guard let image = Self.image(with: data, maxPixelSize: Self.maxArtworkPixelSize)?.kf.decoded else {
                try? cache.diskStorage.remove(forKey: key)
                return nil
            }

            cache.store(image, forKey: key, toDisk: false)
            return image
        } catch {
            FileLog.shared.addMessage("retrieveImageFromCache, exception caught while loading cached image from disk")
        }

        return nil
    }

    /// Downloads an image that isn't cached yet, and posts `artworkDownloaded` once it's stored
    /// so screens that could only show a placeholder (like CarPlay) can reload.
    private func fetchMissingImage(url: URL, options: KingfisherOptionsInfo) {
        let key = url.cacheKey
        let shouldFetch = missingImageFetches.withLock { fetches in
            // Skip images that failed recently (404 or offline), so frequent reloads don't keep requesting them
            if let failedAt = fetches.failedAt[key], Date().timeIntervalSince(failedAt) < Self.missingImageRetryInterval {
                return false
            }
            return fetches.inFlight.insert(key).inserted
        }
        guard shouldFetch else { return }

        let prefetcher = ImagePrefetcher(resources: [url], options: options, completionHandler: { _, failed, completed in
            self.missingImageFetches.withLock { fetches in
                fetches.inFlight.remove(key)
                fetches.failedAt[key] = failed.isEmpty ? nil : Date()
            }

            if !completed.isEmpty {
                NotificationCenter.postOnMainThread(notification: .artworkDownloaded)
            }
        })
        prefetcher.start()
    }

    func image(for episode: BaseEpisode, size: PodcastThumbnailSize) async -> UIImage? {
        await withCheckedContinuation { continuation in
            image(for: episode, size: size) { image in
                continuation.resume(returning: image)
            }
        }
    }

    func image(for episode: BaseEpisode, size: PodcastThumbnailSize, completionHandler: @escaping ((UIImage?) -> Void)) {
        if loadEmbeddedImageIfRequired(in: episode, completion: { image in
            completionHandler(image)
        }) {
            return
        }

        let imageURL: URL
        let options: KingfisherOptionsInfo
        if let userEpisode = episode as? UserEpisode {
            imageURL = userEpisode.urlForImage()
            options = userEpisodeImageOptions
        } else if let episode = episode as? Episode, let parentPodcast = episode.parentPodcast() {
            imageURL = podcastUrl(imageSize: size, uuid: parentPodcast.uuid)
            options = podcastImageOptions
        } else {
            completionHandler(nil)
            return
        }

        KingfisherManager.shared.retrieveImage(with: imageURL, options: options) { result in
            let image = try? result.get().image
            completionHandler(image)
        }
    }

    func save(_ image: UIImage, original: Data? = nil, for episodeUuid: String) {
        store(image, original: original, forKey: episodeUuid, in: subscribedPodcastsCache) { _ in
            NotificationCenter.postOnMainThread(notification: .episodeEmbeddedArtworkLoaded)
        }
    }

    func store(_ image: UIImage, original: Data? = nil, forKey key: String, in cache: ImageCache, completion: ((Bool) -> Void)? = nil) {
        guard let data = original ?? image.dataForImageCache else {
            cache.store(image, forKey: key, toDisk: false)
            completion?(false)
            return
        }

        cache.store(image, original: data, forKey: key, cacheSerializer: Self.originalDataSerializer) { result in
            completion?((try? result.diskCacheResult.get()) != nil)
        }
    }

    private func loadEmbeddedImageIfRequired(in episode: BaseEpisode, into imageView: UIImageView? = nil, completion: ((UIImage?) -> Void)? = nil) -> Bool {
        // if the user has opted to use embedded artwork, try to load that
        guard Settings.loadEmbeddedImages else {
            return false
        }

        if subscribedPodcastsCache.isCached(forKey: episode.uuid) {
            loadEmbeddedArtwork(forKey: episode.uuid, into: imageView, completion: completion)
            return true
        }

        // loading episode artwork from downloaded files can be an expensive operation, so check to see if it's previously failed for this episode
        if episode.downloaded(pathFinder: DownloadManager.shared), !failedEmbeddedLookups.contains(episode.uuid) {
            if let embeddedImage = SJMediaMetadataHelper.embeddedImageForFile(atPath: episode.pathToDownloadedFile(pathFinder: DownloadManager.shared), maxPixelSize: Self.maxArtworkPixelSize) {
                imageView?.image = embeddedImage
                completion?(embeddedImage)
                return true
            } else {
                failedEmbeddedLookups.append(episode.uuid)
                return false
            }
        }

        return false
    }

    private func loadEmbeddedArtwork(forKey key: String, into imageView: UIImageView? = nil, completion: ((UIImage?) -> Void)? = nil) {
        subscribedPodcastsCache.retrieveImage(forKey: key, options: podcastImageOptions) { result in
            switch result {
            case .success(let imageCache):
                imageView?.image = imageCache.image
                completion?(imageCache.image)
            default:
                break
            }
        }
    }

    // MARK: - UserEpisode Images

    func loadUserEpisodeImage(uuid: String, imageView: UIImageView, size: PodcastThumbnailSize, completionHandler: ((Bool) -> Void)?) {
        imageView.image = nil

        let userEpisode = DataManager.shared.findUserEpisode(uuid: uuid)
        let imageSize = size == .page ? 960 : 280
        let url = userEpisode?.urlForImage(size: imageSize) ?? ServerHelper.userEpisodeDefaultImageUrl(isDark: Theme.isDarkTheme, color: 1, size: imageSize)
        if url.isFileURL {
            let provider = LocalFileImageDataProvider(fileURL: url)
            imageView.kf.setImage(with: provider, placeholder: placeHolderImage(size), options: userEpisodeImageOptions + [.transition(.fade(Constants.Animation.defaultAnimationTime))], completionHandler: { result in
                switch result {
                case .success:
                    completionHandler?(true)
                case .failure:
                    completionHandler?(false)
                }
            })
        } else {
            imageView.kf.setImage(with: url, placeholder: placeHolderImage(size), options: userEpisodeImageOptions + [.transition(.fade(Constants.Animation.defaultAnimationTime))], completionHandler: { result in
                switch result {
                case .success:
                    completionHandler?(true)
                case .failure:
                    completionHandler?(false)
                }
            })
        }
    }

    func imageForUserEpisodeColor(color: Int, imageView: UIImageView, size: PodcastThumbnailSize, completionHandler: ((Bool) -> Void)?) {
        imageView.image = nil
        let imageSize = size == .page ? 960 : 280
        let url = ServerHelper.userEpisodeDefaultImageUrl(isDark: Theme.isDarkTheme, color: color, size: imageSize)

        imageView.backgroundColor = AppTheme.userEpisodeColor(number: color)
        imageView.kf.setImage(with: url, placeholder: nil, options: userEpisodeImageOptions + [.transition(.fade(Constants.Animation.defaultAnimationTime))], completionHandler: { result in

            switch result {
            case .success:
                completionHandler?(true)
            case .failure:
                completionHandler?(false)
            }
        })
    }

    func removeUserEpisodeImage(episode: UserEpisode, completionHandler: @escaping () -> Void) {
        let fileUrl = URL(fileURLWithPath: episode.pathToLocalImage())
        userEpisodeCache.removeImage(forKey: fileUrl.cacheKey, fromMemory: true, fromDisk: true, completionHandler: {
            if let serverUrl = episode.imageUrl {
                self.userEpisodeCache.removeImage(forKey: serverUrl, fromMemory: true, fromDisk: true, completionHandler: {
                    completionHandler()
                })
            } else {
                completionHandler()
            }
        })
    }

    // MARK: - Precaching

    func cacheImages(podcastUuid: String) {
        cacheOnDisk(allUrlsFor(podcastUuid: podcastUuid))
    }

    private func cacheOnDisk(_ urls: [URL]) {
        let cache = subscribedPodcastsCache
        let options = podcastImageDiskPrefetchOptions
        DispatchQueue.global(qos: .utility).async {
            let missingUrls = urls.filter { !cache.diskStorage.isCached(forKey: $0.cacheKey) }
            ImagePrefetcher(resources: missingUrls, options: options).start()
        }
    }

    private var podcastImageDiskPrefetchOptions: KingfisherOptionsInfo {
        [.targetCache(subscribedPodcastsCache), .processor(Self.artworkProcessor), .cacheSerializer(Self.originalDataSerializer), .memoryCacheExpiration(.expired), .forceRefresh]
    }

    // this method is designed to be called on app startup (eg: regularly) to check if our image cache needs to be updated
    // it will only update images if the user is on WiFi and also has passed the minimum amount of time since the last refresh
    func updatePodcastImagesIfRequired() {
        if let lastRefreshTime = UserDefaults.standard.object(forKey: Constants.UserDefaults.lastImageRefreshTime) as? Date {
            if fabs(lastRefreshTime.timeIntervalSinceNow) < Constants.Values.minTimeBetweenPodcastImageUpdates {
                return // it's been too soon since the last image refresh, so do nothing
            }
        }

        if !NetworkUtils.shared.isConnectedToUnexpensiveConnection() { return } // we don't auto update podcast images over the cell network

        UserDefaults.standard.set(Date(), forKey: Constants.UserDefaults.lastImageRefreshTime)

        DataManager.shared.setAllPodcastImageVersions(to: 0)
        let cache = subscribedPodcastsCache
        var refreshedCount = 0
        let prefetcher = ImagePrefetcher(resources: allPodcastUrls(), options: podcastImageDiskPrefetchOptions + [.waitForCache], progressBlock: { _, _, completedResources in
            for resource in completedResources.dropFirst(refreshedCount) {
                cache.removeImage(forKey: resource.cacheKey, fromDisk: false)
            }
            refreshedCount = completedResources.count
        })
        prefetcher.start()
    }

    func removeUnrequestedPodcastImages() {
        let requestedSizes = Set(PodcastThumbnailSize.allCases.map { closestImageSize(sizeRequired: Self.sizeFor(imageSize: $0)) })
        let previousSizes = UserDefaults.standard.array(forKey: Constants.UserDefaults.requestedPodcastImageSizes) as? [Int] ?? availablePodcastImageSizes
        let unrequestedSizes = Set(previousSizes).subtracting(requestedSizes)

        if !unrequestedSizes.isEmpty {
            for podcast in DataManager.shared.allPodcasts(includeUnsubscribed: true) {
                for size in unrequestedSizes {
                    try? subscribedPodcastsCache.diskStorage.remove(forKey: ServerHelper.imageUrl(podcastUuid: podcast.uuid, size: size).cacheKey)
                }
            }

            if NetworkUtils.shared.isConnectedToUnexpensiveConnection() {
                cacheAllPodcastImages()
            }
        }

        UserDefaults.standard.set(Array(requestedSizes), forKey: Constants.UserDefaults.requestedPodcastImageSizes)
    }

    private func cacheAllPodcastImages() {
        cacheOnDisk(allPodcastUrls())
    }

    private func allPodcastUrls() -> [URL] {
        var urls = [URL]()
        for podcast in DataManager.shared.allPodcasts(includeUnsubscribed: false) {
            let urlsForPodcast = allUrlsFor(podcastUuid: podcast.uuid)
            urls.append(contentsOf: urlsForPodcast)
        }

        return urls
    }

    private func allUrlsFor(podcastUuid: String) -> [URL] {
        var urls = [URL]()
        urls.append(podcastUrl(imageSize: .list, uuid: podcastUuid))
        urls.append(podcastUrl(imageSize: .grid, uuid: podcastUuid))
        urls.append(podcastUrl(imageSize: .page, uuid: podcastUuid))

        return urls
    }

    // MARK: - Cleanup

    /// Clears every image cache, memory and disk. Used by tvOS logout.
    func clearAllImageCaches() {
        let caches = [searchImageCache, subscribedPodcastsCache, userEpisodeCache, discoverCache, discoverVideoThumbnailCache]
        for cache in caches {
            cache.clearMemoryCache()
            cache.clearDiskCache()
        }
    }

    func clearPodcastCache(recacheWhenDone: Bool) {
        // clear out all the saved colors, since they might change when the images do
        DataManager.shared.setAllPodcastImageVersions(to: 0)

        subscribedPodcastsCache.clearMemoryCache()
        subscribedPodcastsCache.clearDiskCache { [weak self] in
            guard let strongSelf = self else { return }

            if recacheWhenDone {
                strongSelf.cacheAllPodcastImages()
            }

            NotificationCenter.postOnMainThread(notification: Constants.Notifications.podcastImageReCacheRequired)
        }
    }

    func clearCache(podcastUuid: String, recacheWhenDone: Bool) {
        // reset the podcast color version, so it re-downloads that when re-caching the image if required
        DataManager.shared.setPodcastImageVersion(podcastUuid: podcastUuid, version: 0)
        NotificationCenter.default.post(name: Constants.Notifications.podcastUpdated, object: podcastUuid)

        // list and card are the same image, so card is not in the list below
        let listUrl = podcastUrl(imageSize: .list, uuid: podcastUuid)
        subscribedPodcastsCache.removeImage(forKey: listUrl.cacheKey)

        let gridUrl = podcastUrl(imageSize: .grid, uuid: podcastUuid)
        subscribedPodcastsCache.removeImage(forKey: gridUrl.cacheKey)

        let pageUrl = podcastUrl(imageSize: .page, uuid: podcastUuid)
        subscribedPodcastsCache.removeImage(forKey: pageUrl.cacheKey, completionHandler: { [weak self] in
            guard let strongSelf = self else { return }

            if recacheWhenDone {
                strongSelf.cacheImages(podcastUuid: podcastUuid)
            }

            NotificationCenter.postOnMainThread(notification: Constants.Notifications.podcastImageReCacheRequired)
        })
    }

    // MARK: - Backup

    private static func excludeFromBackup(_ url: URL) {
        guard (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup != true else { return }

        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        do {
            try url.setResourceValues(values)
        } catch {
            FileLog.shared.addMessage("ImageManager: failed to exclude \(url.lastPathComponent) from backup: \(error)")
        }
    }

    // MARK: - Subscription Bundle Image

    func loadBundleImage(imageUrl: String, imageView: UIImageView, placeholderSize: PodcastThumbnailSize? = nil) {
        if let url = URL(string: imageUrl) {
            let image = (placeholderSize == nil) ? nil : placeHolderImage(placeholderSize!)
            imageView.kf.setImage(with: url, placeholder: image, options: [.targetCache(discoverCache), .transition(.fade(Constants.Animation.defaultAnimationTime))])
        }
    }

    // MARK: - Cancel support

    func cancelLoad(_ imageView: UIImageView) {
        imageView.kf.cancelDownloadTask()
    }

    // MARK: - Legacy

    func upgradeV2ToV3ArtworkFolder() {
        let path = (NSHomeDirectory() as NSString).appendingPathComponent("Documents/artworkv2")
        removeAllFiles(folder: path)

        // if on WiFi, recache the images to make it a more seamless transition, if not, they'll just get cached as people use the app
        if NetworkUtils.shared.isConnectedToUnexpensiveConnection() {
            cacheAllPodcastImages()
        }
    }

    private func removeAllFiles(folder: String) {
        let fileManager = FileManager()
        guard let dirEnumerator = fileManager.enumerator(atPath: folder) else { return }

        let folderNS = folder as NSString
        for file in dirEnumerator {
            do {
                try fileManager.removeItem(atPath: folderNS.appendingPathComponent(file as! String))
            } catch {}
        }
    }

    // MARK: - Pre-cache newly added podcasts

    @objc private func podcastAddedNotification(notification: Notification) {
        if let podcastUuid = notification.object as? String {
            cacheImages(podcastUuid: podcastUuid)
        }
    }

    // MARK: - Placeholder Image

    private struct PlaceholderKey: Hashable {
        let size: PodcastThumbnailSize
        let isDark: Bool
    }

    private var placeholderImageCache: [PlaceholderKey: UIImage] = [:]

    func placeHolderImage(_ size: PodcastThumbnailSize) -> UIImage? {
        let key = PlaceholderKey(size: size, isDark: Theme.isDarkTheme)
        if let cached = placeholderImageCache[key] {
            return cached
        }
        let name: String
        switch size {
        case .grid:
            name = key.isDark ? "noartwork-grid-dark" : "noartwork-grid"
        case .list:
            name = key.isDark ? "noartwork-list-dark" : "noartwork-list"
        case .page, .detail:
            name = key.isDark ? "noartwork-page-dark" : "noartwork-page"
        }
        guard let image = UIImage(named: name) else { return nil }
        placeholderImageCache[key] = image
        return image
    }

    func podcastUrl(imageSize: PodcastThumbnailSize, uuid: String) -> URL {
        let sizeRequired = ImageManager.sizeFor(imageSize: imageSize)
        let closestSize = closestImageSize(sizeRequired: sizeRequired)

        return ServerHelper.imageUrl(podcastUuid: uuid, size: closestSize)
    }

    private func closestImageSize(sizeRequired: Int) -> Int {
        if availablePodcastImageSizes.contains(sizeRequired) {
            return sizeRequired
        }
        return availablePodcastImageSizes.min { abs($0 - sizeRequired) < abs($1 - sizeRequired) }!
    }

    private static let displayScale = UITraitCollection.current.displayScale

    @MainActor
    static func readDisplayScale() {
        _ = displayScale
    }

    @MainActor
    static func setupManager() {
        KingfisherManager.shared.cache = ImageCache(memoryStorage: memoryStorage, diskStorage: ImageCache.default.diskStorage)
        KingfisherManager.shared.defaultOptions.append(.requestModifier(userAgentModifier))
    }

    /// Sends the Pocket Casts User-Agent on artwork requests, instead of the system default.
    static let userAgentModifier = AnyModifier { request in
        var request = request
        request.addUserAgent()
        return request
    }

    class func sizeFor(imageSize: PodcastThumbnailSize) -> Int {
        let isHighScale = displayScale > 2
        switch imageSize {
        case .list:
            return isHighScale ? 210 : 130
        case .grid:
            return isHighScale ? 400 : 340
        case .page, .detail:
            return isHighScale ? 960 : 680
        }
    }
}

private extension UIImage {
    var dataForImageCache: Data? {
        switch cgImage?.alphaInfo {
        case .some(.none), .some(.noneSkipFirst), .some(.noneSkipLast):
            return jpegData(compressionQuality: 0.9)
        default:
            return pngData()
        }
    }
}
