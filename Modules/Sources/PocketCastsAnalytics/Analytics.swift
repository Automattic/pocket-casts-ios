import Foundation
import PocketCastsUtils
import EventHorizonSDK

public class Analytics: @unchecked Sendable {
    public static let shared = Analytics()

    private struct State: Sendable {
        var adapters: [AnalyticsAdapter]?
        var adaptersRegistered = false
        var appThemeProvider: AnalyticsAppThemeProviding?
    }

    private let state = Mutex(State())

    var analyticsAppThemeProvider: AnalyticsAppThemeProviding? {
        get { state.withLock { $0.appThemeProvider } }
        set { state.withLock { $0.appThemeProvider = newValue } }
    }

    // Whether we have adapters registered or not
    public var adaptersRegistered: Bool {
        state.withLock { $0.adaptersRegistered }
    }

    public static func register(adapters: [AnalyticsAdapter]) {
        Self.shared.state.withLock {
            $0.adapters = adapters
            $0.adaptersRegistered = true
        }
        logCurrentAdapters()
    }

    /// Unregisters all the registered adapters, disabling analytics
    public static func unregister() {
        Self.shared.state.withLock {
            $0.adapters = nil
            $0.adaptersRegistered = false
        }
        logCurrentAdapters()
    }

    public static func add(analyticsAppThemeProvider: AnalyticsAppThemeProviding) {
        Self.shared.analyticsAppThemeProvider = analyticsAppThemeProvider
    }

    /// Convenience method to call Analytics.track*
    public static func track(_ event: AnalyticsEvent, properties: [String: Sendable]? = nil) {
        Self.shared.track(event, properties: properties)
    }

    public func track(_ event: AnalyticsEvent, properties: [String: Sendable]? = nil) {
        _track(event.eventName, properties: properties)
    }

    private func _track(_ eventName: String, properties: [String: Sendable]? = nil) {
        var properties: [String: Sendable] = (properties ?? [:]).mapValues { value -> Sendable in
            if let describable = value as? AnalyticsDescribable {
                return describable.analyticsDescription
            }
            return value
        }
        if let analyticsAppThemeProvider, FeatureFlag.appThemePropertiesLogging.enabled {
            analyticsAppThemeProvider.appThemeProperties.forEach { key, value in
                properties[key] = value
            }
        }
        let adapters = state.withLock { $0.adapters } ?? []
        Task {
            for adapter in adapters {
                await adapter.track(name: eventName, properties: properties)
            }
        }
    }

    public static func logCurrentAdapters() {
#if DEBUG
        FileLog.shared.console("Analytics adapters: \(Self.shared.state.withLock { $0.adapters } ?? [])")
#endif
    }

    public func setAdaptersRegisteredStatus(_ value: Bool) {
        state.withLock { $0.adaptersRegistered = value }
        Self.logCurrentAdapters()
    }
}

// MARK: Analytics (EventHorizon)

extension Analytics {
    public static func send(_ event: some EventHorizonSDK.Trackable) {
        let properties = event.analyticsProperties.mapValues { String(describing: $0) }
        Analytics.shared._track(event.analyticsName, properties: properties)
    }
}

// MARK: - Analytics + Source

extension Analytics {
    public static func track(_ event: AnalyticsEvent, source: Sendable, properties: [String: Sendable]? = nil) {
        var sourceProperties = properties ?? [:]
        sourceProperties["source"] = source

        track(event, properties: sourceProperties)
    }
}

// MARK: - Protocols

/// Allows an object to determine how its described in the context of analytics
public protocol AnalyticsDescribable {
    var analyticsDescription: String { get }
}

/// Classes can implement this to determine their own logic on how to handle each event
public protocol AnalyticsAdapter: Sendable {
    func track(name: String, properties: [String: Sendable]) async
}

public protocol AnalyticsAppThemeProviding: Sendable {
    var appThemeProperties: [String: Sendable] { get }
}

// MARK: - Event Name

extension AnalyticsEvent {
    public var eventName: String {
        rawValue
    }
}
