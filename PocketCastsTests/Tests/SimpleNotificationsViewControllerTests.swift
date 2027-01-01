@testable import podcasts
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

    func testOffMainNotificationIsDeliveredOnMain() async {
        let controller = ObservingViewController()
        controller.addCustomObserver(notificationName, selector: #selector(ObservingViewController.handle(_:)))
        let delivered = expectation(description: "delivered")
        controller.onReceive = { delivered.fulfill() }

        let name = notificationName
        DispatchQueue.global().async {
            NotificationCenter.default.post(name: name, object: nil)
        }

        await fulfillment(of: [delivered], timeout: 5)
        XCTAssertEqual(controller.receivedOnMainThread, [true])
    }

    func testRemovingObserversDropsAQueuedOffMainNotification() {
        let controller = ObservingViewController()
        controller.addCustomObserver(notificationName, selector: #selector(ObservingViewController.handle(_:)))

        let name = notificationName
        let posted = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            NotificationCenter.default.post(name: name, object: nil)
            posted.signal()
        }
        XCTAssertEqual(posted.wait(timeout: .now() + 5), .success)
        controller.removeAllCustomObservers()

        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 5)

        XCTAssertTrue(controller.received.isEmpty)
    }
}

private final class ObservingViewController: SimpleNotificationsViewController {
    var received: [Notification] = []
    var receivedOnMainThread: [Bool] = []
    var onReceive: (() -> Void)?

    @objc func handle(_ notification: Notification) {
        received.append(notification)
        receivedOnMainThread.append(Thread.isMainThread)
        onReceive?()
    }
}
