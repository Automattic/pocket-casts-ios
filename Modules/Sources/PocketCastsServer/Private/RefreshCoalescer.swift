import Foundation
import PocketCastsUtils

/// Runs one library refresh at a time.
///
/// Requests made while a refresh is running share a single follow-up refresh, because the running
/// one may have asked the server before whatever prompted them happened.
final class RefreshCoalescer: @unchecked Sendable {
    typealias Completion = (RefreshFetchResult) -> Void

    private let perform: (@escaping Completion) -> Void

    private let lock = NSLock()
    private var isRunning = false
    private var followUp: [Completion?] = []

    init(perform: @escaping (@escaping Completion) -> Void) {
        self.perform = perform
    }

    func refresh(completion: Completion?) {
        let startsNow = lock.withLock {
            if isRunning {
                followUp.append(completion)
                return false
            }
            isRunning = true
            return true
        }

        if startsNow {
            run([completion])
        } else {
            FileLog.shared.addMessage("Refresh - Already in progress, will refresh again once it finishes")
        }
    }

    private func run(_ completions: [Completion?]) {
        perform { result in
            completions.forEach { $0?(result) }

            let next = self.lock.withLock {
                let next = self.followUp
                self.followUp = []
                self.isRunning = !next.isEmpty
                return next
            }

            if !next.isEmpty {
                self.run(next)
            }
        }
    }
}
