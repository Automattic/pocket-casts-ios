import Foundation
import Network

public final class NetworkUtils: Sendable {

    private let monitor = NWPathMonitor()
    private let nonCellularMonitor = NWPathMonitor(prohibitedInterfaceTypes: [.cellular])
    private let monitorQueue = DispatchQueue(label: "com.pocketcasts.NetworkUtils")
    private let paths = Mutex(Paths())
    private let usesNonCellularWifiCheck = FeatureFlag.nonCellularWifiCheck.enabled

    private struct Paths {
        var current: NWPath?
        var nonCellular: NWPath?
    }

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.paths.withLock { $0.current = path }

            switch path.status {
            case .satisfied:
                FileLog.shared.addMessage("NetworkMonitor: Network is connected isExpensive: \(path.isExpensive)")
            case .unsatisfied:
                FileLog.shared.addMessage("NetworkMonitor: Network is disconnected")
            case .requiresConnection:
                FileLog.shared.addMessage("NetworkMonitor: Network requires connection")
            @unknown default:
                FileLog.shared.addMessage("NetworkMonitor: Unknown path status")
            }
        }
        monitor.start(queue: usesNonCellularWifiCheck ? monitorQueue : .main)

        if usesNonCellularWifiCheck {
            nonCellularMonitor.pathUpdateHandler = { [weak self] path in
                self?.paths.withLock { $0.nonCellular = path }

                FileLog.shared.addMessage("NetworkMonitor: Network without cellular is \(path.status)")
            }
            nonCellularMonitor.start(queue: monitorQueue)
        }
    }

    deinit {
        monitor.cancel()
        nonCellularMonitor.cancel()
    }

    public static let shared = NetworkUtils()

    // MARK: - Connectivity

    public func isConnectedToUnexpensiveConnection() -> Bool {
        if usesNonCellularWifiCheck, let isReachableWithoutCellular {
            return isReachableWithoutCellular
        }

        if FeatureFlag.useCellularNetworkApis.enabled {
            return !monitor.currentPath.usesInterfaceType(.cellular)
        } else {
            return !monitor.currentPath.isExpensive
        }
    }

    public func isConnected() -> Bool {
        monitor.currentPath.status == .satisfied
    }

    private var isReachableWithoutCellular: Bool? {
        paths.withLock { paths in
            guard let current = paths.current, current.status == .satisfied, let nonCellular = paths.nonCellular else {
                return nil
            }
            return nonCellular.status == .satisfied
        }
    }

    /// The state of the network paths, for the logs.
    public func networkDescription() -> String {
        let (current, nonCellular) = paths.withLock { ($0.current, $0.nonCellular) }

        var description = (current ?? monitor.currentPath).logDescription
        if let nonCellular {
            description += ", without cellular: \(nonCellular.status)"
        }
        return description
    }
}

private extension NWPath {
    var logDescription: String {
        var parts = ["\(status)"]
        if status != .satisfied {
            parts.append("reason: \(unsatisfiedReason)")
        }
        let interfaces = availableInterfaces.map { "\($0.name) \($0.type)" }.joined(separator: ", ")
        parts.append("interfaces: [\(interfaces)]")
        parts.append("uses cellular: \(usesInterfaceType(.cellular))")
        parts.append("expensive: \(isExpensive)")
        parts.append("constrained: \(isConstrained)")
        return parts.joined(separator: ", ")
    }
}
