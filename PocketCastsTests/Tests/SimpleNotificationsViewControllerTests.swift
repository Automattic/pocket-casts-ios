@testable import podcasts
import PocketCastsServer
import XCTest

@MainActor
final class SimpleNotificationsViewControllerTests: XCTestCase {
    private let notificationName = Notification.Name("SimpleNotificationsViewControllerTests")

    func testSelectorReceivesNotification() {
        let controller = ObservingViewController()
        controller.addCustomObserver(notificationName, selector: #selector(ObservingViewController.handle(_:)))

        NotificationCenter.default.post(name: notificationName, object: "payload")

        XCTAssertEqual(controller.received.map { $0.object as? String }, ["payload"])
    }

    func testAddingTheSameNameTwiceDeliversOnce() {
        let controller = ObservingViewController()
        controller.addCustomObserver(notificationName, selector: #selector(ObservingViewController.handle(_:)))
        controller.addCustomObserver(notificationName, selector: #selector(ObservingViewController.handle(_:)))

        NotificationCenter.default.post(name: notificationName, object: nil)

        XCTAssertEqual(controller.received.count, 1)
    }

    func testRemoveAllCustomObserversStopsDelivery() {
        let controller = ObservingViewController()
        controller.addCustomObserver(notificationName, selector: #selector(ObservingViewController.handle(_:)))
        controller.removeAllCustomObservers()

        NotificationCenter.default.post(name: notificationName, object: nil)

        XCTAssertTrue(controller.received.isEmpty)
    }

    func testOffMainServerNotificationIsDeliveredOnThePostingThread() {
        let controller = ObservingViewController()
        controller.addCustomObserver(ServerNotifications.syncCompleted, selector: #selector(ObservingViewController.handleOffMain))
        let delivered = expectation(description: "delivered")
        controller.onOffMainDelivery = { isMainThread in
            XCTAssertFalse(isMainThread)
            delivered.fulfill()
        }

        DispatchQueue.global().async {
            NotificationCenter.default.post(name: ServerNotifications.syncCompleted, object: nil)
        }

        wait(for: [delivered], timeout: 5)
        controller.removeAllCustomObservers()
    }
}

private final class ObservingViewController: SimpleNotificationsViewController {
    var received: [Notification] = []
    nonisolated(unsafe) var onOffMainDelivery: ((Bool) -> Void)?

    @objc func handle(_ notification: Notification) {
        received.append(notification)
    }

    @objc nonisolated func handleOffMain() {
        onOffMainDelivery?(Thread.isMainThread)
    }
}
