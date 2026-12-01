import SwiftUI
import Combine
import PocketCastsDataModel
import PocketCastsServer

@MainActor @Observable
class FilesViewModel {

    enum State: Equatable {
        case loading
        case ready
        case empty
    }

    private(set) var state: State = .loading
    private(set) var episodes: [EpisodeRowViewModel] = []

    private let dataManager: DataManager
    private let apiHandler: ApiServerHandler
    private var cancellables: Set<AnyCancellable> = []

    init(dataManager: DataManager = DataManager.shared, apiHandler: ApiServerHandler = .shared) {
        self.dataManager = dataManager
        self.apiHandler = apiHandler
        observeFileChanges()
    }

    func load() {
        if SyncManager.isUserLoggedIn() {
            refreshFromServer()
        } else {
            fetchLocalData()
        }
    }

    /// Asks the server for the latest list of uploaded files. `RetrieveCustomFilesTask`
    /// saves them locally and then posts `userEpisodesRefreshed` (or
    /// `userEpisodesRefreshFailed`), which the observers below turn into a re-read
    /// from the database, so the list is always backed by local data.
    private func refreshFromServer() {
        apiHandler.retrieveCustomFilesTask()
    }

    private func fetchLocalData() {
        Task.detached { [dataManager] in
            let episodes = self.loadEpisodeViewModels(using: dataManager)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.episodes = episodes
                self.state = episodes.isEmpty ? .empty : .ready
            }
        }
    }

    nonisolated private func loadEpisodeViewModels(using dataManager: DataManager) -> [EpisodeRowViewModel] {
        let sortBy = UploadedSort(rawValue: Settings.userEpisodeSortBy) ?? .newestToOldest
        return dataManager.allUserEpisodes(sortedBy: sortBy).map { episode in
            EpisodeRowViewModel(episode: episode, podcast: nil, source: .files)
        }
    }

    private func observeFileChanges() {
        let names: [Notification.Name] = [
            ServerNotifications.userEpisodesRefreshed,
            ServerNotifications.userEpisodesRefreshFailed,
            Constants.Notifications.userEpisodeDeleted,
            Constants.Notifications.userEpisodeUpdated
        ]
        Publishers.MergeMany(names.map { NotificationCenter.default.publisher(for: $0) })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.fetchLocalData()
            }
            .store(in: &cancellables)
    }
}
