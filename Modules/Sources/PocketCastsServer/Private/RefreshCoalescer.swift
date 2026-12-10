import Foundation
import PocketCastsUtils

/// Runs one library refresh at a time.
///
/// Requests made while a refresh is running share a single follow-up refresh, because the running
/// one may have asked the server before whatever prompted them happened.
final class RefreshCoalescer: @unchecked Sendable {
    typealias Completion = (RefreshFetchResult) -> Void

    private struct Request {
        let isNeeded: (() -> Bool)?
        let completion: Completion?
    }

    private let perform: (@escaping Completion) -> Void

    private let lock = NSLock()
    private var isRunning = false
    private var followUp: [Request] = []

    init(perform: @escaping (@escaping Completion) -> Void) {
        self.perform = perform
    }

    /// - Parameter isNeeded: checked before a refresh starts for this request. A request that isn't
    /// needed completes without one.
    func refresh(onlyIf isNeeded: (() -> Bool)? = nil, completion: Completion?) {
        let (isQueued, startsNow) = lock.withLock {
            if isRunning {
                followUp.append(Request(isNeeded: isNeeded, completion: completion))
                return (true, false)
            }
            isRunning = isNeeded?() ?? true
            return (false, isRunning)
        }

        if startsNow {
            run([completion])
        } else if isQueued {
            FileLog.shared.addMessage("Refresh - Already in progress, will check again once it finishes")
        } else {
            completion?(.noData)
        }
    }

    private func run(_ completions: [Completion?]) {
        perform { result in
            completions.forEach { $0?(result) }

            let (next, skipped) = self.lock.withLock {
                var next: [Completion?] = []
                var skipped: [Completion?] = []
                for request in self.followUp {
                    if request.isNeeded?() ?? true {
                        next.append(request.completion)
                    } else {
                        skipped.append(request.completion)
                    }
                }
                self.followUp = []
                self.isRunning = !next.isEmpty
                return (next, skipped)
            }

            skipped.forEach { $0?(result) }

            if !next.isEmpty {
                self.run(next)
            }
        }
    }
}
