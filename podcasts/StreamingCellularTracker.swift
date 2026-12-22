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

    private let bytesProvider: BytesProvider
    private let reportHandler: ReportHandler
    private let currentSession = Mutex<Session?>(nil)

    init(
        bytesProvider: @escaping BytesProvider = StreamingCellularTracker.accessLogBytes,
        reportHandler: @escaping ReportHandler = StreamingCellularTracker.saveReport
    ) {
        self.bytesProvider = bytesProvider
        self.reportHandler = reportHandler
    }

    deinit {
        stopTracking()
    }

    /// Start tracking network usage for a player item
    func startTracking(playerItem: AVPlayerItem, episodeUuid: String?, podcastUuid: String?) {
        let session = Session(
            playerItem: playerItem,
            bytesProvider: bytesProvider,
            reportHandler: { [reportHandler] in reportHandler($0, episodeUuid, podcastUuid) }
        )
        session.start()
        replaceSession(with: session)
    }

    /// Stop tracking and report final network usage
    func stopTracking() {
        replaceSession(with: nil)
    }

    // MARK: - Private

    private func replaceSession(with newSession: Session?) {
        let previousSession = currentSession.withLock { session in
            defer { session = newSession }
            return session
        }
        previousSession?.stop()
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

/// Tracks a single player item, from `startTracking` until it's stopped or replaced.
private final class Session: Sendable {
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.pocketcasts.StreamingCellularTracker")

    private weak let playerItem: AVPlayerItem?
    private let bytesProvider: StreamingCellularTracker.BytesProvider
    private let reportHandler: @Sendable (StreamingUsage.Report) -> Void
    private let usage = Mutex(StreamingUsage())

    init(
        playerItem: AVPlayerItem,
        bytesProvider: @escaping StreamingCellularTracker.BytesProvider,
        reportHandler: @escaping @Sendable (StreamingUsage.Report) -> Void
    ) {
        self.playerItem = playerItem
        self.bytesProvider = bytesProvider
        self.reportHandler = reportHandler
    }

    func start() {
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

    func stop() {
        monitor.cancel()
        NotificationCenter.default.removeObserver(self)

        let bytes = readBytesTransferred()
        if let report = usage.withLock({ $0.finish(bytesTransferred: bytes) }) {
            reportHandler(report)
        }
    }

    @objc private func handleNewAccessLogEntry() {
        monitorQueue.async { [weak self] in
            guard let self else { return }
            let bytes = readBytesTransferred()
            usage.withLock { $0.update(bytesTransferred: bytes) }
        }
    }

    private func handlePathUpdate(_ path: NWPath) {
        let nextConnectionType: NetworkDataUsageManager.ConnectionType = {
            if path.usesInterfaceType(.cellular) {
                return .cellular
            }

            if path.usesInterfaceType(.wifi) {
                return .wifi
            }

            return .unknown
        }()

        let bytes = readBytesTransferred()
        let change = usage.withLock { $0.switchConnection(to: nextConnectionType, bytesTransferred: bytes) }

        guard let change else { return }

        if let report = change.report {
            reportHandler(report)
        }
        FileLog.shared.addMessage("StreamingCellularTracker: Switched connection type to \(nextConnectionType.displayName), starting bytes: \(change.startingBytes)")
    }

    private func readBytesTransferred() -> Int64? {
        playerItem.flatMap(bytesProvider)
    }
}

/// Splits a player item's running total of transferred bytes into reports, one per connection used.
struct StreamingUsage {
    struct Report: Equatable {
        let bytes: Int64
        let connectionType: NetworkDataUsageManager.ConnectionType
    }

    struct ConnectionChange: Equatable {
        let report: Report?
        let startingBytes: Int64
    }

    private var connectionType: NetworkDataUsageManager.ConnectionType = .unknown
    private var latestBytes: Int64 = 0
    private var reportedBytes: Int64 = 0
    private var isFinished = false

    /// Updates the total, which only grows: a `nil` or lower value, such as one read before a
    /// concurrent update, is ignored.
    mutating func update(bytesTransferred: Int64?) {
        guard !isFinished, let bytesTransferred else { return }
        latestBytes = max(latestBytes, bytesTransferred)
    }

    /// Returns `nil` if the connection type is the same or the usage is already finished.
    mutating func switchConnection(to nextConnectionType: NetworkDataUsageManager.ConnectionType, bytesTransferred: Int64?) -> ConnectionChange? {
        guard !isFinished, connectionType != nextConnectionType else { return nil }
        update(bytesTransferred: bytesTransferred)
        let report = takeReport()
        connectionType = nextConnectionType
        return ConnectionChange(report: report, startingBytes: latestBytes)
    }

    /// Returns the last report. Any later call has no effect.
    mutating func finish(bytesTransferred: Int64?) -> Report? {
        guard !isFinished else { return nil }
        update(bytesTransferred: bytesTransferred)
        isFinished = true
        return takeReport()
    }

    private mutating func takeReport() -> Report? {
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
