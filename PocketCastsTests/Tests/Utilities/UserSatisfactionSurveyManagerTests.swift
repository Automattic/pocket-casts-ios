import PocketCastsServer
import PocketCastsUtils
import XCTest

@testable import podcasts

@MainActor
final class UserSatisfactionSurveyManagerTests: XCTestCase {
    private let keys = [
        "surveyPlusUpgradeDate",
        "surveyPlusPurchaseDate",
        Constants.UserDefaults.reviewRequestDates,
        Constants.UserDefaults.surveyPresentationDates,
        Constants.UserDefaults.lastSurveyNotReallyDate
    ]
    private var savedDefaults: [String: Any] = [:]
    private var hadActiveSubscription = false

    override func setUp() async throws {
        for key in keys {
            savedDefaults[key] = UserDefaults.standard.object(forKey: key)
            UserDefaults.standard.removeObject(forKey: key)
        }
        hadActiveSubscription = SubscriptionHelper.hasActiveSubscription()
        SubscriptionHelper.setSubscriptionPaid(1)
    }

    override func tearDown() async throws {
        for key in keys {
            UserDefaults.standard.set(savedDefaults[key], forKey: key)
        }
        SubscriptionHelper.setSubscriptionPaid(hadActiveSubscription ? 1 : 0)
    }

    func testOpeningTheAppAsAnExistingMemberNeverTriggersTheUpgradeSurvey() {
        let manager = makeManager()

        XCTAssertNil(trigger(.applicationOpened, in: manager))
        XCTAssertNil(trigger(.applicationOpened, in: manager))
        XCTAssertNil(manager.plusPurchaseDate)
    }

    func testUpgradeDateSavedByEarlierVersionsIsDropped() {
        UserDefaults.standard.set(daysAgo(60), forKey: "surveyPlusUpgradeDate")

        XCTAssertNil(trigger(.applicationOpened, in: makeManager()))
        XCTAssertNil(UserDefaults.standard.object(forKey: "surveyPlusUpgradeDate"))
    }

    func testRenewalByAMemberIsNotAnUpgrade() {
        let manager = makeManager()

        XCTAssertNil(trigger(.purchaseSuccessful, in: manager))
        XCTAssertNil(manager.plusPurchaseDate)

        XCTAssertNil(trigger(.applicationOpened, in: manager))
        XCTAssertNil(trigger(.purchaseSuccessful, in: manager))
        XCTAssertNil(manager.plusPurchaseDate)
    }

    func testRenewalWhileSignedOutIsNotAnUpgrade() {
        SubscriptionHelper.setSubscriptionPaid(0)
        let manager = makeManager(isLoggedIn: false)

        XCTAssertNil(trigger(.purchaseSuccessful, in: manager))
        XCTAssertNil(manager.plusPurchaseDate)
    }

    func testPurchaseTriggersTheUpgradeSurveyAfterTwoDays() {
        SubscriptionHelper.setSubscriptionPaid(0)
        let manager = makeManager()
        XCTAssertNil(trigger(.applicationOpened, in: manager))

        SubscriptionHelper.setSubscriptionPaid(1)
        XCTAssertNil(trigger(.purchaseSuccessful, in: manager))
        XCTAssertNotNil(manager.plusPurchaseDate)
        XCTAssertNil(trigger(.applicationOpened, in: manager))

        manager.plusPurchaseDate = daysAgo(3)
        XCTAssertEqual(trigger(.applicationOpened, in: manager), .plusUpgraded)
        XCTAssertNotNil(manager.plusPurchaseDate)
    }

    func testOtherTriggersStillShowTheSurvey() {
        let manager = makeManager()

        XCTAssertEqual(trigger(.folderSaved, in: manager), .folderCreated)
        XCTAssertEqual(manager.checkSurveyEligibility(for: .folderCreated), .canShow)

        SubscriptionHelper.setSubscriptionPaid(0)
        XCTAssertEqual(trigger(.episodeStarred, in: manager), .episodeStarred)
        XCTAssertEqual(manager.checkSurveyEligibility(for: .episodeStarred), .canShow)
    }

    func testSurveyIsNotShownWhenTheReviewPromptCannotAppear() {
        XCTAssertEqual(makeManager(buildEnvironment: .testFlight).checkSurveyEligibility(for: .folderCreated), .reviewPromptUnavailable)
        XCTAssertEqual(makeManager(isInForeground: false).checkSurveyEligibility(for: .folderCreated), .appInBackground)
        XCTAssertEqual(makeManager(buildEnvironment: .debug).checkSurveyEligibility(for: .folderCreated), .canShow)

        Settings.addReviewRequested()
        XCTAssertEqual(makeManager().checkSurveyEligibility(for: .folderCreated), .userLeftReview)
    }

    func testBackgroundTriggerIsHeldUntilTheAppOpens() {
        let manager = makeManager(isInForeground: false)
        manager.presentSurveyIfEligible(for: .bookmarkCreated)

        XCTAssertEqual(trigger(.applicationOpened, in: manager), .bookmarkCreated)
        XCTAssertNil(trigger(.applicationOpened, in: manager))
        XCTAssertTrue(Settings.surveyPresentationDates().isEmpty)
    }

    private func makeManager(buildEnvironment: BuildEnvironment = .appStore, isInForeground: Bool = true, isLoggedIn: Bool = true) -> UserSatisfactionSurveyManager {
        UserSatisfactionSurveyManager(buildEnvironment: buildEnvironment, isInForeground: { isInForeground }, isLoggedIn: { isLoggedIn })
    }

    private func trigger(_ event: AnalyticsEvent, in manager: UserSatisfactionSurveyManager) -> SurveyTriggerEvent? {
        manager.mapAnalyticsEventToSurveyTrigger(name: event.eventName, properties: [:])
    }

    private func daysAgo(_ days: Double) -> Date {
        Date().addingTimeInterval(-days * 24 * 60 * 60)
    }
}
