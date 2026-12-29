import SwiftUI
import Combine
import PocketCastsDataModel
import PocketCastsServer

@Observable @MainActor
class UpNextViewModel {
    private var cancellables: Set<AnyCancellable> = []
    private let dataManager: DataManager
    private let refreshManager: RefreshManager
    private var fetchTask: Task<Void, Never>?

    enum State: Equatable, Hashable {
        case loading
        case ready
        case empty
    }

    var state: State = .loading
    var episodes: [EpisodeRowViewModel] = []

    init(dataManager: DataManager = DataManager.shared, refreshManager: RefreshManager = RefreshManager.shared) {
        self.dataManager = dataManager
        self.refreshManager = refreshManager
        observeUpNextChanges()
    }

    func load() {
        refreshServerData()
        fetchLocalData()
    }

    private func refreshServerData() {
        SyncManager.syncReason = nil
        refreshManager.syncUpNext()
    }

    private func fetchLocalData() {
        fetchTask?.cancel()
        fetchTask = Task { [weak self, dataManager] in
            let episodes = await Self.loadEpisodeViewModels(using: dataManager)
            guard !Task.isCancelled, let self else { return }
            
            state = episodes.isEmpty ? .empty : .ready
            self.episodes = episodes
        }
    }
    
    @concurrent nonisolated private static func loadEpisodeViewModels(using dataManager: DataManager) async -> [EpisodeRowViewModel] {
        dataManager.allUpNextEpisodes().dropFirst().map { episode in
            let podcast = (episode as? Episode).flatMap { $0.parentPodcast(dataManager: dataManager) }
            return EpisodeRowViewModel(episode: episode, podcast: podcast, source: .upNext)
        }
    }

    fileprivate func observeUpNextChanges() {
        let notificationsToObserve: [Notification.Name] = [
            Constants.Notifications.upNextQueueChanged,
            Constants.Notifications.upNextEpisodeRemoved,
            Constants.Notifications.upNextEpisodeAdded,
        ]

        let publishers = notificationsToObserve.map {
            NotificationCenter.default.publisher(for: $0).map { _ in () }.eraseToAnyPublisher()
        }

        Publishers.MergeMany(publishers)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else {
                    return
                }
                fetchLocalData()
            }
            .store(in: &cancellables)
    }
}
