import Foundation
import Combine
import PocketCastsServer
import PocketCastsDataModel
import PocketCastsUtils

@MainActor
final class LocalSearchCoordinator {
    @Published private(set) var episodes: [EpisodeSearchResult] = []
    @Published private(set) var isSearchInFlight = false
    @Published private(set) var addedEpisodeCount = 0

    private let playlist: EpisodeFilter
    private let dataManager: DataManager

    private var playlistEpisodeUUIDs = Set<String>()
    private var currentEpisodeSearchTerm = ""
    private var currentSearchPodcastUUID: String?
    private var searchTask: Task<Void, Never>?
    private var preloadTask: Task<Void, Never>?

    init(
        playlist: EpisodeFilter,
        dataManager: DataManager = DataManager.shared
    ) {
        self.playlist = playlist
        self.dataManager = dataManager
    }

    deinit {
        searchTask?.cancel()
    }

    func refreshPlaylistEpisodes() async {
        playlistEpisodeUUIDs = await Self.loadPlaylistEpisodeUUIDs(for: playlist, dataManager: dataManager)
    }

    @concurrent
    nonisolated private static func loadPlaylistEpisodeUUIDs(for playlist: EpisodeFilter, dataManager: DataManager) async -> Set<String> {
        let playlistEpisodes = dataManager.playlistEpisodes(for: playlist)
        return Set(playlistEpisodes.map { $0.uuid })
    }

    func scheduleSearch(for trimmedTerm: String, podcastUuid: String?) {
        cancelPendingSearch()

        guard trimmedTerm.count >= 2, let podcastUuid else {
            clearPendingSearchState()
            return
        }

        scheduleSearchTask(delay: .milliseconds(3), term: trimmedTerm, podcastUuid: podcastUuid)
    }

    func triggerImmediateSearch(for trimmedTerm: String, podcastUuid: String?) {
        cancelPendingSearch()

        guard trimmedTerm.count >= 2, let podcastUuid else {
            clearPendingSearchState()
            return
        }

        scheduleSearchTask(delay: .zero, term: trimmedTerm, podcastUuid: podcastUuid)
    }

    func cancelPendingSearch() {
        searchTask?.cancel()
        searchTask = nil
    }

    func clearResults() {
        cancelPendingSearch()
        clearPendingSearchState()
        cancelPreloadTask()
    }

    private func clearPendingSearchState() {
        isSearchInFlight = false
        episodes = []
        currentEpisodeSearchTerm = ""
        currentSearchPodcastUUID = nil
    }

    private func scheduleSearchTask(delay: Duration, term: String, podcastUuid: String) {
        isSearchInFlight = true
        searchTask = Task { [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard !Task.isCancelled else { return }
            await self?.performSearch(term: term, podcastUuid: podcastUuid)
        }
    }

    func preloadEpisodes(for podcast: Podcast?) {
        cancelPreloadTask()
        episodes = []
        guard let podcast else {
            isSearchInFlight = false
            return
        }

        schedulePreloadTask(for: podcast)
    }

    private func schedulePreloadTask(for podcast: Podcast) {
        cancelPreloadTask()
        isSearchInFlight = true
        preloadTask = Task { [weak self] in
            guard let self else { return }

            episodes = await Self.loadAvailableEpisodes(for: podcast, excluding: playlistEpisodeUUIDs, dataManager: dataManager)
            isSearchInFlight = false
        }
    }

    @concurrent
    nonisolated private static func loadAvailableEpisodes(for podcast: Podcast, excluding playlistUUIDs: Set<String>, dataManager: DataManager) async -> [EpisodeSearchResult] {
        let podcastEpisodes = dataManager.allEpisodes(forPodcastId: podcast.id)
        let sortedEpisodes = podcastEpisodes.sorted { lhs, rhs in
            let lhsDate = lhs.publishedDate ?? lhs.addedDate ?? .distantPast
            let rhsDate = rhs.publishedDate ?? rhs.addedDate ?? .distantPast
            return lhsDate > rhsDate
        }
        let availableEpisodes = sortedEpisodes.filter { !playlistUUIDs.contains($0.uuid) }
        return availableEpisodes.map { EpisodeSearchResult(episode: $0) }
    }

    private func cancelPreloadTask() {
        preloadTask?.cancel()
        preloadTask = nil
    }

    func handleAddEpisode(_ searchResult: EpisodeSearchResult) {
        Task {
            let result = await Self.addEpisode(uuid: searchResult.uuid, to: playlist, dataManager: dataManager)

            guard let episode = result.episode else {
                assertionFailure("Episode should exist")
                return
            }

            Analytics.track(.filterAddEpisodesEpisodeTapped, properties: ["is_playlist_full": result.isFull])

            guard result.didAdd else {
                let theme: any ToastTheme = ToastIconTheme(iconName: "option-alert", iconColor: Theme.shared.primaryIcon01)
                Toast.show(L10n.playlistManualAddEpisodeFullPlaylistToast, theme: theme)
                return
            }

            PlaylistManager.checkForAutoDownloads(in: playlist)

            // For now let's track the event directly here to avoid swift concurrency warning using the PlaylistTypeTrackerProvider
            Analytics.track(
                .episodeAddedToList,
                properties:
                    [
                        "source": "playlist_editor",
                        "playlist_name": playlist.playlistName,
                        "playlist_uuid": playlist.uuid,
                        "episode_uuid": episode.uuid,
                        "podcast_uuid": episode.podcastUuid
                    ]
            )

            playlistEpisodeUUIDs.insert(searchResult.uuid)
            episodes.removeAll { $0.uuid == searchResult.uuid }
            addedEpisodeCount += 1
        }
    }

    @concurrent
    nonisolated private static func addEpisode(uuid: String, to playlist: EpisodeFilter, dataManager: DataManager) async -> (didAdd: Bool, episode: Episode?, isFull: Bool) {
        guard let episode = dataManager.findEpisode(uuid: uuid) else {
            return (didAdd: false, episode: nil, isFull: false)
        }

        let didAdd = dataManager.add(episodes: [episode], to: playlist)
        playlist.syncStatus = SyncStatus.notSynced.rawValue
        dataManager.save(playlist: playlist)

        let isFull = !didAdd
        return (didAdd: didAdd, episode: episode, isFull: isFull)
    }

    private func performSearch(term: String, podcastUuid: String) async {
        currentEpisodeSearchTerm = term
        currentSearchPodcastUUID = podcastUuid
        episodes = []

        let episodeResults = await Self.findEpisodes(with: term, podcastUuid: podcastUuid)

        guard !Task.isCancelled else {
            if currentEpisodeSearchTerm == term, currentSearchPodcastUUID == podcastUuid {
                isSearchInFlight = false
            }
            return
        }

        guard currentEpisodeSearchTerm == term,
              currentSearchPodcastUUID == podcastUuid else {
            return
        }

        episodes = episodeResults
        isSearchInFlight = false
    }

    @concurrent
    nonisolated private static func findEpisodes(with term: String, podcastUuid: String) async -> [EpisodeSearchResult] {
        let matchedEpisodes = DataManager.shared.findEpisodes(with: term, podcastUUID: podcastUuid)
        return matchedEpisodes.map { EpisodeSearchResult(episode: $0) }
    }
}
