import Foundation
import PocketCastsServer
import SwiftUI
import PocketCastsUtils
import StoreKit

@MainActor
public class UserSatisfactionSurveyManager: NSObject {
    public static let shared = UserSatisfactionSurveyManager()

    private var currentEvent: SurveyTriggerEvent?

    var episodeCompletionCount: Int {
        get { UserDefaults.standard.integer(forKey: "surveyEpisodeCompletionCount") }
        set { UserDefaults.standard.set(newValue, forKey: "surveyEpisodeCompletionCount") }
    }

    var plusPurchaseDate: Date? {
        get { UserDefaults.standard.object(forKey: "surveyPlusPurchaseDate") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "surveyPlusPurchaseDate") }
    }

    private var deferredSurveyEvents: [SurveyTriggerEvent: [Date]] = [:]
    private var eventAwaitingForeground: SurveyTriggerEvent?

    private let buildEnvironment: BuildEnvironment
    private let isInForeground: @MainActor () -> Bool
    private let isLoggedIn: @MainActor () -> Bool
    private var hadSubscriptionWhenOpened = SubscriptionHelper.hasActiveSubscription()

    init(
        buildEnvironment: BuildEnvironment = .current,
        isInForeground: @escaping @MainActor () -> Bool = { !UserSatisfactionSurveyManager.foregroundWindowScenes.isEmpty },
        isLoggedIn: @escaping @MainActor () -> Bool = { SyncManager.isUserLoggedIn() }
    ) {
        self.buildEnvironment = buildEnvironment
        self.isInForeground = isInForeground
        self.isLoggedIn = isLoggedIn
        super.init()
    }

    // MARK: - Survey Entry Points

    /// Checks if the survey should be shown based on the event and user context
    func shouldShowSurvey(for event: SurveyTriggerEvent) -> Bool {
        let result = checkSurveyEligibility(for: event)
        FileLog.shared.addMessage("UserSatisfactionSurveyManager: Should show survey for \(event.rawValue): \(result.displayReason)")
        return result.canShow
    }

    /// Checks survey eligibility and returns the specific reason
    func checkSurveyEligibility(for event: SurveyTriggerEvent) -> SurveyCheckResult {
        if let blockedResult = checkReviewPromptAvailability() {
            return blockedResult
        }

        // Check frequency limits (once per 30 days)
        if hasShownSurveyRecently() {
            return .shownRecently
        }

        // Check if user clicked "Not Really" within past 60 days
        if hasUserDeclinedRecently() {
            return .userDeclinedRecently
        }

        // Check user subscription status for appropriate entry points
        let isPlus = SubscriptionHelper.hasActiveSubscription()

        switch event {
        case .thirdEpisodeCompleted, .episodeStarred, .showRated, .filterCreated:
            return !isPlus ? .canShow : .wrongUserType // Free user events
        case .plusUpgraded, .folderCreated, .bookmarkCreated, .customThemeSet, .referralShared:
            return isPlus ? .canShow : .wrongUserType // Plus user events
        case .endOfYearStoryShared, .endOfYearCompleted:
            return .deferredEvent
        }
    }

    /// Presents the survey view
    func presentSurvey(from viewController: UIViewController, event: SurveyTriggerEvent, skipEligibility: Bool = false) {
        guard skipEligibility || shouldShowSurvey(for: event) else { return }

        guard let source = SceneHelper.rootViewController() else {
            assertionFailure("WARNING: Root View Controller not found so survey was not presented")
            FileLog.shared.addMessage("UserSatisfactionSurveyManager: Root View Controller not found so survey was not presented")
            return
        }

        let surveyView = UserSatisfactionSurveyView { [weak self] response in
            switch response {
            case .yes:
                Analytics.track(.userSatisfactionSurveyYesResponse, properties: [
                    "trigger_event": event.rawValue,
                    "user_type": SubscriptionHelper.hasActiveSubscription() ? "plus" : "free"
                ])
                DispatchQueue.main.async {
                    if let windowScene = Self.foregroundWindowScenes.first(where: { $0.activationState == .foregroundActive }) {
                        AppStore.requestReview(in: windowScene)
                        Settings.addReviewRequested()
                        Analytics.track(.appStoreReviewRequested, properties: ["source": AnalyticsSource.userSatisfactionSurvey])
                    }
                }
                self?.currentEvent = nil
            case .no:
                Analytics.track(.userSatisfactionSurveyNoResponse, properties: [
                    "trigger_event": event.rawValue,
                    "user_type": SubscriptionHelper.hasActiveSubscription() ? "plus" : "free"
                ])
                Settings.setSurveyNotReallyResponse()
                EmailHelper().presentSupportDialog(source, type: .satisfactionSurvey)
                self?.currentEvent = nil
            }
        }

        let hostingController = ThemedHostingController(rootView: surveyView, background: \.primaryUi01)

        // Let the hosting controller size itself
        hostingController.sizingOptions = .intrinsicContentSize
        hostingController.presentationController?.delegate = self

        if let sheet = hostingController.sheetPresentationController {
            sheet.detents = [
                .custom { context in
                    let size = hostingController.sizeThatFits(in: CGSize(width: context.maximumDetentValue, height: .greatestFiniteMagnitude))
                    return size.height
                }
            ]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 24
        }

        source.present(hostingController, animated: true) { [weak self] in
            if event == .plusUpgraded {
                self?.plusPurchaseDate = nil
            }
        }
        currentEvent = event
        Settings.addSurveyPresented()
        Analytics.track(.userSatisfactionSurveyShown, properties: [
            "trigger_event": event.rawValue,
            "user_type": SubscriptionHelper.hasActiveSubscription() ? "plus" : "free"
        ])
    }

    // MARK: - Helper Methods

    private static var foregroundWindowScenes: [UIWindowScene] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { [.foregroundActive, .foregroundInactive].contains($0.activationState) }
    }

    /// Returns the reason the App Store review prompt can't appear, or `nil` if nothing the app can detect prevents it
    private func checkReviewPromptAvailability() -> SurveyCheckResult? {
        if hasUserLeftReview() {
            return .userLeftReview
        }
        if buildEnvironment == .testFlight {
            return .reviewPromptUnavailable
        }
        if !isInForeground() {
            return .appInBackground
        }
        return nil
    }

    private func hasUserLeftReview() -> Bool {
        return !Settings.reviewRequestDates().isEmpty
    }

    private func hasShownSurveyRecently() -> Bool {
        let surveyDates = Settings.surveyPresentationDates()
        guard let lastSurveyDate = surveyDates.last else { return false }

        let thirtyDaysAgo = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        return lastSurveyDate > thirtyDaysAgo
    }

    private func hasUserDeclinedRecently() -> Bool {
        guard let lastDeclineDate = Settings.lastSurveyNotReallyDate() else { return false }

        let sixtyDaysAgo = Date().addingTimeInterval(-60 * 24 * 60 * 60)
        return lastDeclineDate > sixtyDaysAgo
    }
}

extension UserSatisfactionSurveyManager: UIAdaptivePresentationControllerDelegate {
    public func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        Analytics.track(.userSatisfactionSurveyDismissed, properties: [
            "trigger_event": currentEvent?.rawValue ?? "unknown",
            "user_type": SubscriptionHelper.hasActiveSubscription() ? "plus" : "free"
        ])
        currentEvent = nil
    }
}

// MARK: - AnalyticsAdapter

extension UserSatisfactionSurveyManager: AnalyticsAdapter {
    public func track(name: String, properties: [String: Sendable]) async {
        let handled = handleDeferredSurveyReleaseIfNeeded(for: name, properties: properties)

        guard handled == false else {
            // We already triggered a deferred event so skip this
            return
        }

        guard let analyticsEvent = mapAnalyticsEventToSurveyTrigger(name: name, properties: properties) else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.presentSurveyIfEligible(for: analyticsEvent)
        }
    }

    func mapAnalyticsEventToSurveyTrigger(name: String, properties: [String: Sendable]) -> SurveyTriggerEvent? {
        switch name {
        case AnalyticsEvent.episodeStarred.eventName:
            return .episodeStarred
        case AnalyticsEvent.ratingScreenSubmitTapped.eventName:
            return .showRated
        case AnalyticsEvent.filterCreated.eventName:
            return .filterCreated
        case AnalyticsEvent.folderSaved.eventName:
            return .folderCreated
        case AnalyticsEvent.bookmarkEditFormSubmitted.eventName:
            return .bookmarkCreated
        case AnalyticsEvent.referralPassShared.eventName:
            return .referralShared
        case AnalyticsEvent.settingsAppearanceThemeChanged.eventName:
            return .customThemeSet
        case AnalyticsEvent.episodeMarkedAsPlayed.eventName:
            return handleEpisodeCompletion()
        case AnalyticsEvent.purchaseSuccessful.eventName:
            return handlePlusUpgrade()
        case AnalyticsEvent.applicationOpened.eventName:
            return handleAppOpened()
        case AnalyticsEvent.endOfYearStoryShared.eventName:
            return .endOfYearStoryShared
        case AnalyticsEvent.endOfYearStoryShown.eventName:
            if properties["story"] as? String == "ending" {
                return .endOfYearCompleted
            }
            return nil
        default:
            return nil
        }
    }

    func presentSurveyIfEligible(for event: SurveyTriggerEvent, allowDeferral: Bool = true) {
        let result = allowDeferral ? checkSurveyEligibility(for: event) : checkReviewPromptAvailability() ?? .canShow

        switch result {
        case .canShow:
            guard let topViewController = SceneHelper.rootViewController() else { return }
            presentSurvey(from: topViewController, event: event, skipEligibility: !allowDeferral)
        case .deferredEvent:
            deferSurveyTrigger(event)
        case .appInBackground:
            eventAwaitingForeground = event
        default:
            break
        }
    }

    private func deferSurveyTrigger(_ event: SurveyTriggerEvent, ) {
        var dates: [Date] = deferredSurveyEvents[event] ?? []
        dates.append(Date())
        deferredSurveyEvents[event] = dates
    }

    private func handleDeferredSurveyReleaseIfNeeded(for analyticsEventName: String, properties: [String: Sendable]) -> Bool {
        let readyEvents = deferredSurveyEvents
            .filter { $0.key.shouldShowAnalytics(for: analyticsEventName, properties: properties) }

        readyEvents.forEach { deferredSurveyEvents.removeValue(forKey: $0.key) }

        guard let event = readyEvents.first else { return false }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.presentSurveyIfEligible(for: event.key, allowDeferral: false)
        }

        return true
    }

    private func handleEpisodeCompletion() -> SurveyTriggerEvent? {
        episodeCompletionCount += 1

        if episodeCompletionCount == 3 {
            return .thirdEpisodeCompleted
        }

        return nil
    }

    private func handlePlusUpgrade() -> SurveyTriggerEvent? {
        guard isLoggedIn(), !hadSubscriptionWhenOpened else { return nil }

        let date = Date()
        FileLog.shared.addMessage("UserSatisfactionSurveyManager: Saved plus purchase date at \(date)")
        plusPurchaseDate = date

        return nil
    }

    private func handleAppOpened() -> SurveyTriggerEvent? {
        hadSubscriptionWhenOpened = SubscriptionHelper.hasActiveSubscription()
        UserDefaults.standard.removeObject(forKey: "surveyPlusUpgradeDate")

        if let event = eventAwaitingForeground {
            eventAwaitingForeground = nil
            return event
        }

        guard let plusPurchaseDate else { return nil }

        let daysAgo: Double = 2
        let timeAgo = Date().addingTimeInterval(-daysAgo * 24 * 60 * 60)
        if plusPurchaseDate <= timeAgo {
            return .plusUpgraded
        }

        return nil
    }
}

// MARK: - Survey Check Result

enum SurveyCheckResult {
    case canShow
    case userLeftReview
    case reviewPromptUnavailable
    case appInBackground
    case shownRecently
    case userDeclinedRecently
    case wrongUserType
    case deferredEvent // For event types that should be prompted later based on another event

    var displayReason: String {
        switch self {
        case .canShow:
            return "Can show survey"
        case .userLeftReview:
            return "User has already left a review"
        case .reviewPromptUnavailable:
            return "App Store review prompt can't appear in TestFlight builds"
        case .appInBackground:
            return "App is in the background"
        case .shownRecently:
            return "Survey shown recently (within 30 days)"
        case .userDeclinedRecently:
            return "User declined recently (within 60 days)"
        case .wrongUserType:
            return "Event not applicable for user type"
        case .deferredEvent:
            return "Deferred waiting for future event"
        }
    }

    var canShow: Bool {
        switch self {
        case .canShow:
            true
        default:
            false
        }
    }
}

// MARK: - Survey Trigger Events

enum SurveyTriggerEvent: String, CaseIterable {
    // Free user events
    case thirdEpisodeCompleted = "third_episode_completed"
    case episodeStarred = "episode_starred"
    case showRated = "show_rated"
    case filterCreated = "filter_created"

    // Plus user events
    case plusUpgraded = "plus_upgraded"
    case folderCreated = "folder_created"
    case bookmarkCreated = "bookmark_created"
    case customThemeSet = "custom_theme_set"
    case referralShared = "referral_shared"

    // Shared events
    case endOfYearStoryShared = "end_of_year_story_shared"
    case endOfYearCompleted = "end_of_year_completed"
}

private extension SurveyTriggerEvent {
    func shouldShowAnalytics(for event: String, properties: [String: Sendable]) -> Bool {
        switch self {
        case .endOfYearStoryShared, .endOfYearCompleted:
            if AnalyticsEvent.endOfYearStoriesDismissed.eventName == event {
                return true
            }
            return false
        default:
            return false
        }
    }
}
