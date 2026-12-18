import AVFoundation
import PocketCastsUtils

/// Activates and deactivates the shared `AVAudioSession` on one serial queue, so the blocking calls
/// stay off the main thread and run in the order they were requested.
final class AudioSessionController: Sendable {
    private let queue = DispatchQueue(label: "au.com.pocketcasts.AudioSessionQueue", qos: .userInitiated)
    private let pendingDeactivation = Mutex<UUID?>(nil)

    /// Configures the session for spoken audio and activates it, cancelling any pending deactivation.
    /// Calls `completion` off the main thread with whether the session was activated.
    func activate(completion: @escaping (Bool) -> Void) {
        pendingDeactivation.value = nil
        queue.async {
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio)
                #if os(watchOS)
                    session.activate(options: []) { activated, _ in
                        completion(activated)
                    }
                #else
                    try session.setActive(true)
                    FileLog.shared.addMessage("activating audio session succeeded")
                    completion(true)
                #endif
            } catch {
                FileLog.shared.addMessage("activating audio session failed \(error.localizedDescription)")
                completion(false)
            }
        }
    }

    /// Deactivates the session after `delay`, unless it's activated or another deactivation is requested before then.
    func deactivate(after delay: TimeInterval) {
        let request = UUID()
        pendingDeactivation.value = request
        queue.asyncAfter(deadline: .now() + delay) { [self] in
            let isLatestRequest = pendingDeactivation.withLock { pending in
                guard pending == request else { return false }
                pending = nil
                return true
            }
            guard isLatestRequest else { return }

            do {
                try AVAudioSession.sharedInstance().setActive(false)
                FileLog.shared.addMessage("deactivateAudioSession succeeded")
            } catch {
                FileLog.shared.addMessage("deactivateAudioSession failed")
            }
        }
    }
}
