import AVFoundation
import Foundation
import Network
import PocketCastsDataModel
import PocketCastsUtils

/// Tracks network data usage for AVPlayer streaming by monitoring network path changes
/// and querying AVPlayerItem access logs for bytes transferred.
///
/// This is used for direct AVPlayer streaming (when not using MediaExporterResourceLoaderDelegate).
/// For cached streaming, network tracking is handled by MediaExporterResourceLoaderDelegate's
/// URLSessionTaskMetrics.
///
/// DB writes happen only on connection type changes and when tracking stops (not during streaming).
/// An access log observer keeps an in-memory byte count up to date so that flushes are accurate.
#if !os(watchOS)
final class StreamingCellularTracker: Sendable {
    typealias BytesProvider = @Sendable (AVPlayerItem) -> Int64?
    typealias ReportHandler = @Sendable (_ usage: StreamingUsage.Report, _ episodeUuid: String?, _ podcastUuid: String?) -> Void

    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.pocketcasts.StreamingCellularTracker")

    private weak let playerItem: AVPlayerItem?
    private let episodeUuid: String?
    private let podcastUuid: String?
    private let bytesProvider: BytesProvider
    private let reportHandler: ReportHandler
    private let usage = Mutex(StreamingUsage())

    /// Starts tracking network usage for a player item
    init(
        playerItem: AVPlayerItem,
        episodeUuid: String?,
        podcastUuid: String?,
        bytesProvider: @escaping BytesProvider = StreamingCellularTracker.accessLogBytes,
        reportHandler: @escaping ReportHandler = StreamingCellularTracker.saveReport
    ) {
        self.playerItem = playerItem
        self.episodeUuid = episodeUuid
        self.podcastUuid = podcastUuid
        self.bytesProvider = bytesProvider
        self.reportHandler = reportHandler

        monitor.pathUpdateHandler = { [weak self] path in
            self?.handlePathUpdate(path)
        }
        monitor.start(queue: monitorQueue)

        // Observe access log changes to keep our in-memory byte count current.
        // No DB writes happen here — we only flush on connection change or stop.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleNewAccessLogEntry),
            name: .AVPlayerItemNewAccessLogEntry,
            object: playerItem
        )
    }

    deinit {
        stop()
    }

    /// Stops tracking and reports the final network usage
    func stop() {
        monitor.cancel()
        NotificationCenter.default.removeObserver(self)

        let bytes = readBytesTransferred()
        report(usage.withLock { $0.takeReport(bytesTransferred: bytes) })
    }

    // MARK: - Private

    @objc private func handleNewAccessLogEntry() {
        monitorQueue.async { [weak self] in
            guard let self else { return }
            let bytes = readBytesTransferred()
            usage.withLock { $0.update(bytesTransferred: bytes) }
        }
    }

    private func handlePathUpdate(_ path: NWPath) {
        let connectionType: NetworkDataUsageManager.ConnectionType = {
            if path.usesInterfaceType(.cellular) {
                return .cellular
            }

            if path.usesInterfaceType(.wifi) {
                return .wifi
            }

            return .unknown
        }()

        let bytes = readBytesTransferred()
        report(usage.withLock { $0.switchConnection(to: connectionType, bytesTransferred: bytes) })
    }

    private func readBytesTransferred() -> Int64? {
        playerItem.flatMap(bytesProvider)
    }

    private func report(_ report: StreamingUsage.Report?) {
        guard let report else { return }
        reportHandler(report, episodeUuid, podcastUuid)
    }

    @Sendable
    private static func accessLogBytes(for playerItem: AVPlayerItem) -> Int64? {
        playerItem.accessLog()?.events.reduce(0) { $0 + $1.numberOfBytesTransferred }
    }

    @Sendable
    private static func saveReport(_ usage: StreamingUsage.Report, episodeUuid: String?, podcastUuid: String?) {
        guard FeatureFlag.trackNetworkDataUsage.enabled else { return }

        FileLog.shared.addMessage("StreamingCellularTracker: Reporting \(usage.bytes) bytes of \(usage.connectionType.displayName) streaming for episode: \(episodeUuid ?? "unknown")")

        DataManager.shared.networkDataUsageManager.add(
            episodeUuid: episodeUuid,
            podcastUuid: podcastUuid,
            bytesStreamed: usage.bytes,
            operationType: .stream,
            connectionType: usage.connectionType,
            sessionType: .foreground
        )
    }
}

/// Splits a player item's running total of transferred bytes into reports, one per connection used.
struct StreamingUsage {
    struct Report: Equatable {
        let bytes: Int64
        let connectionType: NetworkDataUsageManager.ConnectionType
    }

    private var connectionType: NetworkDataUsageManager.ConnectionType = .unknown
    private var latestBytes: Int64 = 0
    private var reportedBytes: Int64 = 0

    /// Updates the total, which only grows: a `nil` or lower value, such as one read before a
    /// concurrent update, is ignored.
    mutating func update(bytesTransferred: Int64?) {
        latestBytes = max(latestBytes, bytesTransferred ?? 0)
    }

    /// Returns the unreported bytes of the previous connection, if the connection type changed.
    mutating func switchConnection(to nextConnectionType: NetworkDataUsageManager.ConnectionType, bytesTransferred: Int64?) -> Report? {
        guard connectionType != nextConnectionType else { return nil }
        defer { connectionType = nextConnectionType }
        return takeReport(bytesTransferred: bytesTransferred)
    }

    /// Returns the bytes transferred since the last report, or `nil` if there are none.
    mutating func takeReport(bytesTransferred: Int64?) -> Report? {
        update(bytesTransferred: bytesTransferred)
        guard latestBytes > reportedBytes else { return nil }
        defer { reportedBytes = latestBytes }
        return Report(bytes: latestBytes - reportedBytes, connectionType: connectionType)
    }
}

private extension NetworkDataUsageManager.ConnectionType {
    var displayName: String {
        switch self {
        case .unknown:
            return "unknown"
        case .wifi:
            return "wifi"
        case .cellular:
            return "cellular"
        }
    }
}
#endif
