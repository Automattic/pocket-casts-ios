import Foundation

class SiriPodcastSearchManager {
    func matchUtteranceToPodcast(searchString: String) -> SiriPodcastItem? {
        guard let sharedDefaults = UserDefaults(suiteName: SharedConstants.GroupUserDefaults.groupContainerId),
              let serializedPodcasts = sharedDefaults.object(forKey: SharedConstants.GroupUserDefaults.siriSearchItems) as? Data,
              let subscribedPodcasts = try? JSONDecoder().decode([SiriPodcastItem].self, from: serializedPodcasts) else { return nil }

        return SiriPodcastItem.bestMatch(for: searchString, in: subscribedPodcasts)
    }
}
