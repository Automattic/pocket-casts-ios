import Combine
import Foundation
import Observation
import PocketCastsDataModel

/// Subclasses must also be annotated with `@Observable`, otherwise the properties they add aren't tracked.
@MainActor @Observable
class EpisodeViewModel {
    var episode: BaseEpisode
    var inUpNext = false
    var downloadProgress: DownloadProgress?

    let playSourceViewModel = PlaySourceHelper.playSourceViewModel
    @ObservationIgnored var cancellables = Set<AnyCancellable>()
    @ObservationIgnored private var alreadyHydrated = false

    init(episode: BaseEpisode) {
        self.episode = episode
    }

    /// Loads the episode's details and starts observing changes.
    /// Call this when the view is shown. Views create these models eagerly, so `init` has to stay cheap.
    final func hydrate() {
        if alreadyHydrated {
            return
        }
        alreadyHydrated = true

        if episode.hasOnlyUuid {
            reloadEpisode()
        }
        inUpNext = playSourceViewModel.inUpNext(forEpisode: episode)
        if episode.downloading() {
            downloadProgress = currentDownloadProgress
        }
        updateDerivedState()

        observeChanges()
    }

    /// Called when `episode`, `inUpNext` or `downloadProgress` is updated. Override to refresh the properties that depend on them.
    func updateDerivedState() {}

    /// Subscribes to the notifications that affect the episode. Overrides must call `super`.
    func observeChanges() {
        Publishers.Notification.downloadStatusChanged
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self, isForThisEpisode(notification) else { return }
                downloadProgress = nil
                reloadEpisode()
                updateDerivedState()
            }
            .store(in: &cancellables)

        Publishers.Notification.downloadProgress
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self, isForThisEpisode(notification) else { return }
                if !episode.downloading() {
                    reloadEpisode()
                }
                downloadProgress = currentDownloadProgress
                updateDerivedState()
            }
            .store(in: &cancellables)

        Publishers.Notification.upNextEpisodeChanged
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self, isForThisEpisode(notification) else { return }
                updateInUpNext()
            }
            .store(in: &cancellables)

        Publishers.Notification.upNextQueueChanged
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateInUpNext()
            }
            .store(in: &cancellables)
    }

    private var currentDownloadProgress: DownloadProgress? {
        DownloadManager.shared.progressManager.progress(forEpisodeUuid: episode.uuid)
    }

    func isForThisEpisode(_ notification: Notification) -> Bool {
        notification.object as? String == episode.uuid
    }

    private func reloadEpisode() {
        episode = DataManager.shared.findBaseEpisode(uuid: episode.uuid) ?? episode
    }

    private func updateInUpNext() {
        let isInUpNext = playSourceViewModel.inUpNext(forEpisode: episode)
        // Queue changes reach every model, so skip the ones they don't affect
        guard isInUpNext != inUpNext else { return }
        inUpNext = isInUpNext
        updateDerivedState()
    }
}
