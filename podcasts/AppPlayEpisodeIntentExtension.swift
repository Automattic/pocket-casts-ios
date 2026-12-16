import PocketCastsDataModel
import PocketCastsUtils

extension PlayEpisodeIntent {
    @MainActor
    func intentPlayback(_ episodeUuid: String) {
        FileLog.shared.addMessage("PlayEpisodeIntent called for episode \(episodeUuid)")

        AppStartup.shared.whenReady {
            play(episodeUuid)
        }
    }

    @MainActor
    private func play(_ episodeUuid: String) {
        guard let podcastEpisode = DataManager.shared.findBaseEpisode(uuid: episodeUuid) else {
            FileLog.shared.addMessage("PlayEpisodeIntent error: episode not found")
            return
        }

        AnalyticsPlaybackHelper.shared.currentSource = .interactiveWidget
        let current = PlaybackManager.shared.currentEpisode

        if current?.uuid == podcastEpisode.uuid {
            Analytics.track(.widgetInteraction, properties: ["action": PlaybackManager.shared.isPlaying ? "pause" : "play"])
            PlaybackActionHelper.playPause()
        } else {
            // Ideally we should use PlaybackActionHelper here
            // However this can potentially trigger an UI and does a lot of other checks
            // that is not as performant as this call.
            PlaybackManager.shared.load(episode: podcastEpisode, autoPlay: true, overrideUpNext: false)
            Analytics.track(.widgetInteraction, properties: ["action": "play"])
        }
    }
}
