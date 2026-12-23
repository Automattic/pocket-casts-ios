import AVFoundation
import PocketCastsUtils

/// Configures, activates and deactivates the shared audio session for playback, off the main thread.
final class AudioSessionManager {
    /// Runs every activation and deactivation, so they can't overlap or be reordered.
    private let queue = DispatchQueue(label: "AudioSessionQueue", qos: .userInitiated)

    /// Identifies the latest request. A deactivation only goes ahead if this hasn't changed since it
    /// was requested, so a newer activation or delayed deactivation supersedes it.
    private let latestRequestID = Mutex(0)

    /// Activates the audio session, calling `completion` on the main queue once it has.
    func activate(completion: (@MainActor (Bool) -> Void)?) {
        let completeOnMain: (Bool) -> Void = { activated in
            DispatchQueue.main.async { completion?(activated) }
        }

        startRequest()

        queue.async {
            do {
                try self.setPlaybackCategory()
                #if os(watchOS)
                    AVAudioSession.sharedInstance().activate(options: []) { activated, _ in
                        completeOnMain(activated)
                    }
                #else
                    try AVAudioSession.sharedInstance().setActive(true)
                    FileLog.shared.addMessage("activating audio session succeeded")
                    completeOnMain(true)
                #endif
            } catch {
                FileLog.shared.addMessage("activating audio session failed \(error.localizedDescription)")
                completeOnMain(false)
            }
        }
    }

    /// Deactivates the audio session after a short wait, unless a newer request supersedes it.
    func deactivateAfterDelay() {
        let requestID = startRequest()

        // iOS gets cranky if you try to de-activate a session that's playing audio, and calling pause doesn't immediately cause audio to stop playing, so as a workaround wait a bit then do it
        queue.asyncAfter(deadline: .now() + 3.seconds) { [weak self] in
            self?.performDeactivate(requestID: requestID)
        }
    }

    /// Deactivates the audio session without waiting, unless `isPlaying` returns `true` or a newer request supersedes it.
    func deactivate(unless isPlaying: () -> Bool) {
        // Read before checking `isPlaying`, so that playback starting after the check supersedes the deactivation
        let requestID = latestRequestID.value
        guard !isPlaying() else { return }

        queue.async {
            self.performDeactivate(requestID: requestID)
        }
    }

    func setVideoMode() {
        queue.async {
            try? AVAudioSession.sharedInstance().setMode(.moviePlayback)
        }
    }

    // MARK: - Private

    /// Supersedes any pending deactivation, returning the ID of the new request.
    @discardableResult
    private func startRequest() -> Int {
        latestRequestID.withLock { requestID in
            requestID += 1
            return requestID
        }
    }

    /// Must be called on `queue`.
    private func performDeactivate(requestID: Int) {
        guard latestRequestID.value == requestID else { return }

        do {
            try AVAudioSession.sharedInstance().setActive(false)
            FileLog.shared.addMessage("deactivateAudioSession succeeded")
        } catch {
            FileLog.shared.addMessage("deactivateAudioSession failed \(error.localizedDescription)")
        }
    }

    private func setPlaybackCategory() throws {
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio)
    }
}
