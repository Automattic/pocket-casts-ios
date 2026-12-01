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
    private(set) var sortOrder: UploadedSort = UploadedSort(rawValue: Settings.userEpisodeSortBy) ?? .newestToOldest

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

    /// Persists the sort order to the same setting the iOS Files screen uses, then reloads the list.
    func setSortOrder(_ order: UploadedSort) {
        guard order != sortOrder else { return }
        Settings.userEpisodeSortBy = order.rawValue
        sortOrder = order
        Analytics.track(.uploadedFilesSortByChanged, properties: ["sort_order": order])
        fetchLocalData()
    }

    /// Asks the server for the latest list of uploaded files. `RetrieveCustomFilesTask`
    /// saves them locally and then posts `userEpisodesRefreshed` (or
    /// `userEpisodesRefreshFailed`), which the observers below turn into a re-read
    /// from the database, so the list is always backed by local data.
    private func refreshFromServer() {
        apiHandler.retrieveCustomFilesTask()
    }

    private func fetchLocalData() {
        Task.detached { [dataManager, sortOrder] in
            let episodes = self.loadEpisodeViewModels(using: dataManager, sortedBy: sortOrder)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.episodes = episodes
                self.state = episodes.isEmpty ? .empty : .ready
            }
        }
    }

    nonisolated private func loadEpisodeViewModels(using dataManager: DataManager, sortedBy sortOrder: UploadedSort) -> [EpisodeRowViewModel] {
        dataManager.allUserEpisodes(sortedBy: sortOrder).map { episode in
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
