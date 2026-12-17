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
        // Without precise timing, AVFoundation estimates the duration of an MP3 that has no Xing/Info
        // header from the first frames, which is wrong for VBR files. With it, AVFoundation counts the
        // frames of such files and still reads the header of the others. Only ask for it for files on
        // disk: for a stream, it can download the whole episode first.
        if url.isFileURL, FeatureFlag.preciseDownloadedEpisodeDuration.enabled {
            options[AVURLAssetPreferPreciseDurationAndTimingKey] = true
        }
        let asset = AVURLAsset(url: url, options: options)
        return AVPlayerItem(asset: asset, automaticallyLoadedAssetKeys: [.tracks])
    }
}
