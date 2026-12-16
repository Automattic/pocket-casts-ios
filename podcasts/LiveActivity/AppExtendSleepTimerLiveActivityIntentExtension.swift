import Foundation

extension ExtendSleepTimerLiveActivityIntent {
    @MainActor
    func extendSleepTimer(by duration: TimeInterval) {
        AppStartup.shared.whenReady {
            PlaybackManager.shared.extendSleepTimer(by: duration, source: .liveActivity)
        }
    }
}
