import Combine
import Foundation
import Observation
import PocketCastsDataModel

@Observable
final class EpisodeDetailsViewModel: EpisodeViewModel {
    var shouldDismiss = false
    var isPlaying = false
    var isCurrentlyPlaying = false
    var actionRequiresConfirmation: EpisodeAction?
    var actions: [EpisodeAction] = []
    var supportsPodcastNavigation = false
    private(set) var displayInfo = ""

    let playlist: AutoplayHelper.Playlist?

    var parentPodcast: Podcast? {
        (episode as? Episode)?.parentPodcast()
    }

    init(episode: BaseEpisode, playlist: AutoplayHelper.Playlist?) {
        self.playlist = playlist
        super.init(episode: episode)
    }

    override func updateDerivedState() {
        isPlaying = playSourceViewModel.isPlaying(forEpisode: episode)
        isCurrentlyPlaying = playSourceViewModel.isCurrentlyPlaying(episode: episode)
        actions = availableActions()
        displayInfo = episode.displayableInfo()
        supportsPodcastNavigation = playSourceViewModel.supportsPodcastNavigation(forEpisode: episode)
    }

    override func observeChanges() {
        super.observeChanges()

        Publishers.Notification.playbackChanged
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateDerivedState()
            }
            .store(in: &cancellables)

        Publishers.Merge3(
            Publishers.Notification.episodeArchiveStatusChanged,
            Publishers.Notification.episodeStarredChanged,
            Publishers.Notification.dataUpdated
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            guard let self, let fetchedEpisode = playSourceViewModel.fetchEpisode(uuid: episode.uuid) else { return }
            episode = fetchedEpisode
            updateDerivedState()
        }
        .store(in: &cancellables)

        Publishers.Notification.userEpisodeDeleted
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self, isForThisEpisode(notification) else { return }
                if let fetchedEpisode = playSourceViewModel.fetchEpisode(uuid: episode.uuid) {
                    episode = fetchedEpisode
                    updateDerivedState()
                } else {
                    shouldDismiss = true
                }
            }
            .store(in: &cancellables)
    }

    private func availableActions() -> [EpisodeAction] {
        var actions = [EpisodeAction]()

        // Download actions
        if playSourceViewModel.downloaded(episode: episode) {
            actions.append(.deleteDownload)
        } else if episode.downloading() || episode.queued() {
            actions.append(.pauseDownload)
        } else {
            actions.append(.download)
        }

        // Up Next actions
        if inUpNext {
            actions.append(.removeFromQueue)
        }

        if !isCurrentlyPlaying {
            actions.append(contentsOf: [.playNext, .playLast])
        }

        if let episode = episode as? Episode {
            // Archive actions
            actions.append(episode.archived ? .unarchive : .archive)

            // Star actions
            actions.append(episode.keepEpisode ? .unstar : .star)
        }

        // Mark played actions
        actions.append(episode.played() ? .markUnplayed : .markPlayed)

        return actions
    }

    func playPauseTapped() {
        playSourceViewModel.playPauseTapped(withEpisode: episode, playlist: playlist)
    }

    func handleEpisodeAction(_ action: EpisodeAction, wasConfirmed: Bool = false, dismiss: () -> Void) {
        let recievedConfirmation = !playSourceViewModel.requiresConfirmation(forAction: action) || wasConfirmed
        guard recievedConfirmation else {
            actionRequiresConfirmation = action
            return
        }

        switch action {
        case .download:
            playSourceViewModel.download(episode: episode)
        case .pauseDownload:
            playSourceViewModel.pauseDownload(forEpisode: episode)
        case .deleteDownload:
            playSourceViewModel.deleteDownload(forEpisode: episode)
        case .removeFromQueue:
            playSourceViewModel.removeFromUpNext(episode: episode)
        case .playNext:
            playSourceViewModel.addToUpNext(episode: episode, toTop: true)
        case .playLast:
            playSourceViewModel.addToUpNext(episode: episode, toTop: false)
        case .archive:
            playSourceViewModel.archive(episode: episode)
        case .unarchive:
            playSourceViewModel.unarchive(episode: episode)
        case .star:
            playSourceViewModel.setStarred(true, episode: episode)
        case .unstar:
            playSourceViewModel.setStarred(false, episode: episode)
        case .markPlayed:
            playSourceViewModel.markPlayed(episode: episode)
        case .markUnplayed:
            playSourceViewModel.markAsUnplayed(episode: episode)
        }

        if action.shouldDismiss {
            dismiss()
        }
    }
}
