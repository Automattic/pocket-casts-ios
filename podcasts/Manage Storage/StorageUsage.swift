import Foundation
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils

/// A part of the storage the app uses on the device.
enum StorageCategory: String, CaseIterable, Identifiable {
    case downloads
    case files
    case streamingCache
    case artwork
    case cachedContent
    case database
    case other

    var id: Self { self }

    var title: String {
        switch self {
        case .downloads: L10n.manageStorageDownloads
        case .files: L10n.files
        case .streamingCache: L10n.manageStorageStreamingCache
        case .artwork: L10n.manageStorageArtwork
        case .cachedContent: L10n.manageStorageCachedContent
        case .database: L10n.manageStorageDatabase
        case .other: L10n.manageStorageOther
        }
    }

    var systemImage: String {
        switch self {
        case .downloads: "arrow.down.circle.fill"
        case .files: "folder.fill"
        case .streamingCache: "waveform"
        case .artwork: "photo.fill"
        case .cachedContent: "doc.text.fill"
        case .database: "cylinder.split.1x2.fill"
        case .other: "ellipsis"
        }
    }

    /// What the user can do with the category.
    var action: Action {
        switch self {
        case .downloads, .files: .manage
        case .streamingCache, .artwork, .cachedContent: .clear
        case .database, .other: .none
        }
    }

    enum Action {
        /// Opens the screen that manages this category.
        case manage
        /// Clears the cache in place.
        case clear
        case none
    }

    /// The form sections that list the categories.
    enum Group: CaseIterable, Identifiable {
        case downloads
        case caches
        case appData

        var id: Self { self }

        var title: String {
            switch self {
            case .downloads: L10n.downloads
            case .caches: L10n.manageStorageCaches
            case .appData: L10n.manageStorageAppData
            }
        }

        var footer: String? {
            switch self {
            case .downloads: nil
            case .caches: L10n.manageStorageCachesFooter
            case .appData: L10n.manageStorageAppDataFooter
            }
        }

        var categories: [StorageCategory] {
            switch self {
            case .downloads: [.downloads, .files]
            case .caches: [.streamingCache, .artwork, .cachedContent]
            case .appData: [.database, .other]
            }
        }
    }
}

/// How much space each part of the app's storage takes up on the device.
struct StorageUsage: Equatable {
    var sizes: [StorageCategory: Int64]

    /// The free space left on the device.
    var availableCapacity: Int64?

    var total: Int64 {
        sizes.values.reduce(0, +)
    }

    func size(of category: StorageCategory) -> Int64 {
        sizes[category] ?? 0
    }

    /// The categories that take up space, largest first.
    var categoriesBySize: [StorageCategory] {
        StorageCategory.allCases
            .filter { size(of: $0) > 0 }
            .sorted { size(of: $0) > size(of: $1) }
    }
}

extension StorageUsage {
    /// Measures the app's storage. Walks the app's folders, so call it off the main thread.
    static func measure() -> StorageUsage {
        var sizes: [StorageCategory: Int64] = [:]

        let (downloads, files) = measureDownloads()
        sizes[.downloads] = downloads
        sizes[.files] = files + allocatedSize(of: URL(fileURLWithPath: UploadManager.shared.customImageDirectory))
        sizes[.streamingCache] = allocatedSize(of: URL(fileURLWithPath: DownloadManager.shared.streamingBufferDirectory))
            + allocatedSize(of: URL(fileURLWithPath: DownloadManager.shared.tempDownloadFolder))
        sizes[.artwork] = ImageManager.shared.diskCacheDirectories.reduce(0) { $0 + allocatedSize(of: $1) }
        sizes[.cachedContent] = contentCaches().reduce(0) { $0 + Int64($1.currentDiskUsage) }
        sizes[.database] = DataManager.databaseFilePaths().reduce(0) { $0 + allocatedSize(of: URL(fileURLWithPath: $1)) }

        let measured = sizes.values.reduce(0, +)
        sizes[.other] = max(0, appContainersSize() - measured)

        return StorageUsage(sizes: sizes, availableCapacity: FileManager.deviceRemainingFreeSpaceInBytes)
    }

    /// The caches of show notes, transcripts, chapters and Discover, which load from the network again when needed.
    static func contentCaches() -> [URLCache] {
        [
            ShowInfoDataRetriever.makeCache(),
            TranscriptsDataRetriever.makeCache(),
            PodcastIndexChapterDataRetriever.makeCache(),
            GeneratedEpisodeMetadataRetriever.makeCache(),
            DiscoverServerHandler.shared.discoveryCache
        ]
    }

    /// Splits the downloads folder into downloaded episodes and downloaded files (user episodes).
    private static func measureDownloads() -> (downloads: Int64, files: Int64) {
        let userEpisodeUuids = Set(DataManager.shared.allUserEpisodes(sortedBy: .newestToOldest).map(\.uuid))
        var downloads: Int64 = 0
        var files: Int64 = 0
        forEachFile(in: URL(fileURLWithPath: DownloadManager.shared.podcastsDirectory)) { url, size in
            if userEpisodeUuids.contains(url.deletingPathExtension().lastPathComponent) {
                files += size
            } else {
                downloads += size
            }
        }
        return (downloads, files)
    }

    /// The size of everything the app keeps on the device: its own container and the shared app group container.
    private static func appContainersSize() -> Int64 {
        var size = allocatedSize(of: URL(fileURLWithPath: NSHomeDirectory()))
        if let groupContainer = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedConstants.GroupUserDefaults.groupContainerId) {
            size += allocatedSize(of: groupContainer)
        }
        return size
    }

    private static let resourceKeys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]

    /// The space a file, or every file in a folder, takes up on disk.
    private static func allocatedSize(of url: URL) -> Int64 {
        var total: Int64 = 0
        forEachFile(in: url) { _, size in
            total += size
        }
        return total
    }

    private static func forEachFile(in url: URL, _ body: (URL, Int64) -> Void) {
        if let size = allocatedFileSize(of: url) {
            body(url, size)
            return
        }
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(resourceKeys), errorHandler: { _, _ in true }) else {
            return
        }
        for case let fileURL as URL in enumerator {
            if let size = allocatedFileSize(of: fileURL) {
                body(fileURL, size)
            }
        }
    }

    private static func allocatedFileSize(of url: URL) -> Int64? {
        guard let values = try? url.resourceValues(forKeys: resourceKeys), values.isRegularFile == true else {
            return nil
        }
        return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
    }
}
