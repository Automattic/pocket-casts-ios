import Foundation
@testable import PocketCastsUtils
import XCTest

@MainActor
final class NotificationObserversTests: XCTestCase {
    private let notificationName = Notification.Name("NotificationObserversTests")
    private let center = NotificationCenter()

    func testHandlerReceivesNotificationPostedOnMainRightAway() {
        let observers = NotificationObservers(center: center)
        var received: [String?] = []
        observers.observe(notificationName) { received.append($0.object as? String) }

        center.post(name: notificationName, object: "payload")

        XCTAssertEqual(received, ["payload"])
    }

    func testObservingTheSameNameTwiceDeliversOnce() {
        let observers = NotificationObservers(center: center)
        var count = 0
        observers.observe(notificationName) { _ in count += 1 }
        observers.observe(notificationName) { _ in count += 1 }

        center.post(name: notificationName, object: nil)

        XCTAssertEqual(count, 1)
    }

    func testRemoveAllStopsDelivery() {
        let observers = NotificationObservers(center: center)
        var count = 0
        observers.observe(notificationName) { _ in count += 1 }
        observers.removeAll()

        center.post(name: notificationName, object: nil)

        XCTAssertEqual(count, 0)
    }

    func testDeallocatingRemovesObservers() {
        var observers: NotificationObservers? = NotificationObservers(center: center)
        var count = 0
        observers?.observe(notificationName) { _ in count += 1 }
        observers = nil

        center.post(name: notificationName, object: nil)

        XCTAssertEqual(count, 0)
    }

    func testObservingOnATargetPassesTheTargetToTheHandler() {
        let observers = NotificationObservers(center: center)
        let target = Target()
        observers.observe(notificationName, on: target) { $0.received.append($1.object as? String) }

        center.post(name: notificationName, object: "payload")

        XCTAssertEqual(target.received, ["payload"])
    }

    func testObservingOnATargetDoesNotRetainIt() {
        let observers = NotificationObservers(center: center)
        var target: Target? = Target()
        weak var weakTarget = target
        var count = 0
        observers.observe(notificationName, on: target!) { _, _ in count += 1 }
        target = nil

        center.post(name: notificationName, object: nil)

        XCTAssertNil(weakTarget)
        XCTAssertEqual(count, 0)
    }

    func testOffMainNotificationIsDeliveredOnMain() async {
        let observers = NotificationObservers(center: center)
        let delivered = expectation(description: "delivered")
        var deliveredOnMain: [Bool] = []
        observers.observe(notificationName) { _ in
            deliveredOnMain.append(Thread.isMainThread)
            delivered.fulfill()
        }

        postFromBackgroundAndWait()

        await fulfillment(of: [delivered], timeout: 5)
        XCTAssertEqual(deliveredOnMain, [true])
    }

    func testRemoveAllDropsAQueuedOffMainNotification() {
        let observers = NotificationObservers(center: center)
        var count = 0
        observers.observe(notificationName) { _ in count += 1 }

        postFromBackgroundAndWait()
        observers.removeAll()
        drainMainQueue()

        XCTAssertEqual(count, 0)
    }

    func testObservingAgainDropsANotificationQueuedForThePreviousObserver() {
        let observers = NotificationObservers(center: center)
        var received: [String] = []
        observers.observe(notificationName) { _ in received.append("previous") }

        postFromBackgroundAndWait()
        observers.removeAll()
        observers.observe(notificationName) { _ in received.append("current") }
        drainMainQueue()

        XCTAssertEqual(received, [])
    }

    /// Posts from a background queue and returns once `post` has returned there, without running the main queue.
    private func postFromBackgroundAndWait() {
        let center = center
        let notificationName = notificationName
        let posted = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            center.post(name: notificationName, object: nil)
            posted.signal()
        }
        XCTAssertEqual(posted.wait(timeout: .now() + 5), .success)
    }

    private func drainMainQueue() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 5)
    }

    private final class Target {
        var received: [String?] = []
    }
}
