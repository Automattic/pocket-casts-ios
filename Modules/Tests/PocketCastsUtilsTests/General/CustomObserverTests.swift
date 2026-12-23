@testable import PocketCastsUtils
import XCTest

@MainActor
final class CustomObserverTests: XCTestCase {
    private let notificationName = Notification.Name("CustomObserverTests")

    func testMainThreadNotificationIsDeliveredSynchronously() {
        let observer = RecordingObserver()
        observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handle(_:)))

        NotificationCenter.default.post(name: notificationName, object: "payload")

        XCTAssertEqual(observer.received.map { $0.object as? String }, ["payload"])
    }

    func testSelectorWithoutArgumentsIsCalled() {
        let observer = RecordingObserver()
        observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handleWithoutArguments))

        NotificationCenter.default.post(name: notificationName, object: "payload")

        XCTAssertEqual(observer.callsWithoutArguments, 1)
    }

    func testAddingTheSameNameTwiceDeliversOnce() {
        let observer = RecordingObserver()
        observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handle(_:)))
        observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handle(_:)))

        NotificationCenter.default.post(name: notificationName, object: nil)

        XCTAssertEqual(observer.received.count, 1)
    }

    func testObserversCanBeAddedAgainAfterRemoval() {
        let observer = RecordingObserver()
        observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handle(_:)))
        observer.removeAllCustomObservers()
        NotificationCenter.default.post(name: notificationName, object: nil)
        XCTAssertTrue(observer.received.isEmpty)

        observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handle(_:)))
        NotificationCenter.default.post(name: notificationName, object: nil)

        XCTAssertEqual(observer.received.count, 1)
    }

    func testOffMainNotificationIsDeliveredOnMain() async {
        let observer = RecordingObserver()
        observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handle(_:)))
        let delivered = expectation(description: "delivered")
        observer.onReceive = { delivered.fulfill() }

        let name = notificationName
        DispatchQueue.global().async {
            NotificationCenter.default.post(name: name, object: nil)
        }

        await fulfillment(of: [delivered], timeout: 5)
        XCTAssertEqual(observer.receivedOnMainThread, [true])
    }

    func testRemovingObserversDropsAQueuedOffMainNotification() {
        let observer = RecordingObserver()
        observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handle(_:)))

        let name = notificationName
        let posted = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            NotificationCenter.default.post(name: name, object: nil)
            posted.signal()
        }
        XCTAssertEqual(posted.wait(timeout: .now() + 5), .success)
        observer.removeAllCustomObservers()

        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 5)

        XCTAssertTrue(observer.received.isEmpty)
    }

    func testObserverIsReleasedWithoutRemovingObservers() {
        weak var weakObserver: RecordingObserver?
        autoreleasepool {
            let observer = RecordingObserver()
            observer.addCustomObserver(notificationName, selector: #selector(RecordingObserver.handle(_:)))
            weakObserver = observer
        }

        XCTAssertNil(weakObserver)
        NotificationCenter.default.post(name: notificationName, object: nil)
    }
}

private final class RecordingObserver: CustomObserver {
    var received: [Notification] = []
    var receivedOnMainThread: [Bool] = []
    var callsWithoutArguments = 0
    var onReceive: (() -> Void)?

    @objc func handle(_ notification: Notification) {
        received.append(notification)
        receivedOnMainThread.append(Thread.isMainThread)
        onReceive?()
    }

    @objc func handleWithoutArguments() {
        callsWithoutArguments += 1
    }
}
