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
    /// While a server refresh is in flight, an empty local list keeps the spinner
    /// instead of flashing the empty state before the files arrive.
    private var isRefreshing = false

    init(dataManager: DataManager = DataManager.shared, apiHandler: ApiServerHandler = .shared) {
        self.dataManager = dataManager
        self.apiHandler = apiHandler
        observeFileChanges()
    }

    /// Shows the files stored locally straight away, then refreshes them from the
    /// server when signed in.
    func load() {
        if SyncManager.isUserLoggedIn() {
            isRefreshing = true
            refreshFromServer()
        }
        fetchLocalData()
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
                if !episodes.isEmpty {
                    self.state = .ready
                } else {
                    self.state = self.isRefreshing ? .loading : .empty
                }
            }
        }
    }

    nonisolated private func loadEpisodeViewModels(using dataManager: DataManager, sortedBy sortOrder: UploadedSort) -> [EpisodeRowViewModel] {
        dataManager.allUserEpisodes(sortedBy: sortOrder).map { episode in
            EpisodeRowViewModel(episode: episode, podcast: nil, source: .files)
        }
    }

    private func observeFileChanges() {
        let refreshNames: [Notification.Name] = [
            ServerNotifications.userEpisodesRefreshed,
            ServerNotifications.userEpisodesRefreshFailed
        ]
        Publishers.MergeMany(refreshNames.map { NotificationCenter.default.publisher(for: $0) })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.isRefreshing = false
                self?.fetchLocalData()
            }
            .store(in: &cancellables)

        let changeNames: [Notification.Name] = [
            Constants.Notifications.userEpisodeDeleted,
            Constants.Notifications.userEpisodeUpdated
        ]
        Publishers.MergeMany(changeNames.map { NotificationCenter.default.publisher(for: $0) })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.fetchLocalData()
            }
            .store(in: &cancellables)
    }
}
