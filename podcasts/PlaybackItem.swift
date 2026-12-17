import AVFoundation
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils

class PlaybackItem: NSObject {
    var episode: BaseEpisode

    init(episode: BaseEpisode) {
        self.episode = episode
    }

    func createPlayerItem() -> AVPlayerItem? {
        guard let url = EpisodeManager.url(for: episode) else { return nil }
        // there is now an official, working way to set the user-agent for every request
        // https://developer.apple.com/documentation/avfoundation/avurlassethttpuseragentkey
        var options: [String: Any] = [AVURLAssetHTTPUserAgentKey: ServerConstants.Values.appUserAgent]
        // Precise timing makes AVFoundation read the whole file for its real duration instead of
        // estimating it from the first frames, which is wrong for VBR MP3s without a Xing header.
        // Only ask for it for files on disk: for a stream, it can download the whole episode first.
        if url.isFileURL, FeatureFlag.preciseDownloadedEpisodeDuration.enabled {
            options[AVURLAssetPreferPreciseDurationAndTimingKey] = true
        }
        let asset = AVURLAsset(url: url, options: options)
        return AVPlayerItem(asset: asset, automaticallyLoadedAssetKeys: [.tracks])
    }
}
