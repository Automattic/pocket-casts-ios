import DifferenceKit
import SwiftUI
import PocketCastsDataModel
import PocketCastsServer
import UIKit

class StarredViewController: PCViewController {
    private let episodesDataManager = EpisodesDataManager()

    @IBOutlet var starredTable: UITableView! {
        didSet {
            registerCells()
            starredTable.estimatedRowHeight = 80
            starredTable.rowHeight = UITableView.automaticDimension
            starredTable.allowsMultipleSelectionDuringEditing = true
            registerLongPress()
        }
    }

    @IBOutlet var loadingIndicator: UIActivityIndicatorView!

    var episodes = [ListEpisode]() {
        didSet {
            refreshContentUnavailable()
            if !isMultiSelectEnabled {
                // Show the Select button only when there's something to select
                setupNavBar()
            }
        }
    }
    private let refreshQueue = OperationQueue()
    var cellHeights: [IndexPath: CGFloat] = [:]

    lazy var episodeDetailSelection = EpisodeDetailRowSelection { [weak self] uuid in
        guard let self, !isMultiSelectEnabled, let row = episodes.firstIndex(where: { $0.episode.uuid == uuid }) else { return nil }
        return IndexPath(row: row, section: 0)
    }

    @MainActor
    var isMultiSelectEnabled: Bool = false {
        didSet {
            setupNavBar()
            setHidesEnclosingTabBar(isMultiSelectEnabled, animated: false)
            starredTable.beginUpdates()
            starredTable.setEditing(isMultiSelectEnabled, animated: true)
            starredTable.endUpdates()
            insetAdjuster.isMultiSelectEnabled = isMultiSelectEnabled
            if isMultiSelectEnabled {
                Analytics.track(.starredMultiSelectEntered)
                multiSelectFooter.setSelectedCount(count: selectedEpisodes.count)
                multiSelectFooterBottomConstraint.constant = Constants.effectiveFooterViewPadding
                if let selectedIndexPath = longPressMultiSelectIndexPath {
                    starredTable.selectIndexPath(selectedIndexPath)
                    longPressMultiSelectIndexPath = nil
                }
            } else {
                Analytics.track(.starredMultiSelectExited)
                selectedEpisodes.removeAll()
            }
        }
    }

    var multiSelectGestureInProgress = false
    var longPressMultiSelectIndexPath: IndexPath?
    @IBOutlet var multiSelectFooter: MultiSelectFooterView! {
        didSet {
            multiSelectFooter.delegate = self
        }
    }

    @IBOutlet var multiSelectFooterBottomConstraint: NSLayoutConstraint!

    var selectedEpisodes = [ListEpisode]() {
        didSet {
            multiSelectFooter.setSelectedCount(count: selectedEpisodes.count)
            updateSelectAllBtn()
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        refreshQueue.maxConcurrentOperationCount = 1
        self.title = L10n.statusStarred
        (view as? ThemeableView)?.style = .primaryUi02
        setupNavBar()
        insetAdjuster.setupInsetAdjustmentsForMiniPlayer(scrollView: starredTable)
        if SyncManager.isUserLoggedIn() {
            refreshEpisodesFromServer(animated: false)
        } else {
            refreshEpisodesFromDatabase(animated: false)
        }
        addEventObservers()
        Analytics.track(.starredShown)
    }

    func refreshEpisodesFromServer(animated: Bool) {
        loadingIndicator.isHidden = false
        loadingIndicator.startAnimating()
        refreshQueue.addOperation {
            ApiServerHandler.shared.retrieveStarred { episodes in
                guard let episodes else {
                    DispatchQueue.main.sync {
                        self.loadingIndicator.stopAnimating()
                    }
                    self.refreshEpisodesFromDatabase(animated: animated)

                    return
                }

                var newData = [ListEpisode]()
                for episode in episodes {
                    newData.append(ListEpisode(episode: episode, tintColor: AppTheme.appTintColor))
                }

                DispatchQueue.main.sync { [weak self] in
                    guard let strongSelf = self else { return }
                    strongSelf.loadingIndicator.stopAnimating()
                    strongSelf.starredTable.isHidden = (newData.isEmpty)
                    if animated {
                        let changeSet = StagedChangeset(source: strongSelf.episodes, target: newData)
                        strongSelf.starredTable.reload(using: changeSet, with: .none, setData: { data in
                            strongSelf.episodes = data
                        })
                    } else {
                        strongSelf.episodes = newData
                        strongSelf.starredTable.reloadData()
                    }
                    strongSelf.episodeDetailSelection.restoreSelection()
                }
            }
        }
    }

    func refreshEpisodesFromDatabase(animated: Bool) {
        refreshQueue.addOperation { [weak self] in
            guard let self else { return }
            let newData = self.episodesDataManager.starredEpisodes()

            DispatchQueue.main.sync {
                self.starredTable.isHidden = (newData.isEmpty)
                if animated {
                    let changeSet = StagedChangeset(source: self.episodes, target: newData)
                    self.starredTable.reload(using: changeSet, with: .none, setData: { data in
                        self.episodes = data
                    })
                } else {
                    self.episodes = newData
                    self.starredTable.reloadData()
                }
                self.episodeDetailSelection.restoreSelection()
            }
        }
    }

    private func addEventObservers() {
        addCustomObserver(Constants.Notifications.episodeStarredChanged, selector: #selector(refreshEpisodesFromNotification(notification:)))
        addCustomObserver(Constants.Notifications.episodeArchiveStatusChanged, selector: #selector(refreshEpisodesFromNotification(notification:)))
        addCustomObserver(Constants.Notifications.episodePlayStatusChanged, selector: #selector(refreshEpisodesFromNotification(notification:)))
        addCustomObserver(Constants.Notifications.manyEpisodesChanged, selector: #selector(refreshEpisodesFromNotification(notification:)))
    }

    @objc private func refreshEpisodesFromNotification(notification: Notification) {
        refreshEpisodesFromDatabase(animated: true)
    }

    deinit {
        removeAllCustomObservers()
    }

    func setupNavBar() {
        if isMultiSelectEnabled {
            super.customRightBtn = UIBarButtonItem(title: L10n.cancel, style: .plain, target: self, action: #selector(cancelTapped))
            super.customRightBtn?.accessibilityLabel = L10n.accessibilityCancelMultiselect
        } else if episodes.isEmpty {
            // Nothing to select on the empty state, so don't offer multi-select
            super.customRightBtn = nil
        } else {
            super.customRightBtn = UIBarButtonItem(title: L10n.select, style: .plain, target: self, action: #selector(selectTapped))
            super.customRightBtn?.accessibilityLabel = L10n.select
        }

        navigationItem.leftBarButtonItem = isMultiSelectEnabled ? UIBarButtonItem(title: L10n.selectAll, style: .done, target: self, action: #selector(selectAllTapped)) : nil
        navigationItem.backBarButtonItem = isMultiSelectEnabled ? nil : UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
    }

    private func refreshContentUnavailable() {
        var config: UIContentConfiguration?

        if episodes.isEmpty {
            let title = L10n.profileStarredNoEpisodesTitle
            let message = L10n.profileStarredNoEpisodesDesc
            config = ContentUnavailableConfiguration.emptyState(title: title, message: message, icon: { Image("star_empty") })
        }

        self.contentUnavailableConfiguration = config
    }
}

// MARK: - Analytics

extension StarredViewController: AnalyticsSourceProvider {
    var analyticsSource: AnalyticsSource {
        .starred
    }
}
