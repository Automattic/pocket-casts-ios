import DifferenceKit
import PocketCastsDataModel
import PocketCastsUtils
import UIKit

class PodcastSettingsViewController: PCViewController {
    var podcast: Podcast
    var episodes = [ArraySection<String, ListItem>]()
    var onUnsubscribe: (() -> Void)?

    let debounce = Debounce(delay: Constants.defaultDebounceTime)

    enum TableRow { case autoDownload, notifications, upNext, globalUpNext, upNextPosition, playbackEffects, skipFirst, skipLast, autoArchive, inFilters, siriShortcut, unsubscribe, feedError }

    var existingShortcut: Any?

    @IBOutlet var settingsTable: UITableView! {
        didSet {
            registerCells()
        }
    }

    init(podcast: Podcast) {
        self.podcast = podcast
        super.init(nibName: "PodcastSettingsViewController", bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        updateExistingSortcutData()
        title = L10n.settingsTitle

        settingsTable.rowHeight = UITableView.automaticDimension
        settingsTable.estimatedRowHeight = UITableView.automaticDimension

        if navigationController?.viewControllers.first === self {
            customRightBtn = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(doneTapped))
            insetAdjuster = InsetAdjuster(ignoreMiniPlayer: true)
        }
        insetAdjuster.setupInsetAdjustmentsForMiniPlayer(scrollView: settingsTable)

        NotificationCenter.default.addObserver(self, selector: #selector(podcastUpdated(_:)), name: Constants.Notifications.podcastUpdated, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        changeNavTint(titleColor: nil, iconsColor: podcast.navIconTintColor(), backgroundColor: podcast.navigationBarTintColor())
        settingsTable.reloadData()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        addCustomObserver(Constants.Notifications.podcastColorsDownloaded, selector: #selector(colorsDidDownload))
        settingsTable.reloadData()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        removeAllCustomObservers()
    }

    override func handleThemeChanged() {
        updateColors()
    }

    @objc private func colorsDidDownload(_ notification: Notification) {
        guard let uuidLoaded = notification.object as? String else { return }

        if podcast.uuid == uuidLoaded {
            if let updatedPodcast = DataManager.shared.findPodcast(uuid: podcast.uuid) {
                podcast = updatedPodcast
                updateColors()
            }
        }
    }

    private func updateColors() {
        changeNavTint(titleColor: nil, iconsColor: podcast.navIconTintColor(), backgroundColor: podcast.navigationBarTintColor())
        settingsTable.reloadData()
    }

    func updateExistingSortcutData() {
        SiriShortcutsManager.shared.voiceShortcut(for: podcast, completion: { voiceShortcut in
            self.existingShortcut = voiceShortcut
            DispatchQueue.main.async {
                self.settingsTable.reloadData()
            }
        })
    }

    func unsubscribe() {
        var downloadedCount = 0

        for object in episodes[1].elements {
            guard let listEpisode = object as? ListEpisode else { continue }

            if listEpisode.episode.episodeStatus == DownloadStatus.downloaded.rawValue {
                downloadedCount += 1
            }
        }
        let title: String
        let message: String?
        if downloadedCount > 0 {
            title = L10n.downloadedFilesConf(downloadedCount)
            message = L10n.downloadedFilesConfMessageNew
        } else {
            title = L10n.podcastUnfollowConfirmationTitle(podcast.title ?? "")
            message = nil
        }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L10n.cancel, style: .cancel))
        alert.addAction(UIAlertAction(title: L10n.unfollow, style: .destructive) { [weak self] _ in
            self?.performUnsubscribe()
        })
        present(alert, animated: true)
    }

    private func performUnsubscribe() {
        PodcastManager.shared.unsubscribe(podcast: podcast)
        if let onUnsubscribe {
            onUnsubscribe()
        } else {
            navigationController?.popToRootViewController(animated: true)
        }
        Analytics.track(.podcastUnsubscribed, properties: ["source": analyticsSource, "uuid": podcast.uuid])
    }

    @objc private func doneTapped() {
        dismiss(animated: true)
    }

    @objc func podcastUpdated(_ notification: Notification) {
        guard let podcastUuid = notification.object as? String, podcastUuid == podcast.uuid, let updatedPodcast = DataManager.shared.findPodcast(uuid: podcastUuid) else { return }

        podcast = updatedPodcast
    }
}

extension PodcastSettingsViewController: AnalyticsSourceProvider {
    var analyticsSource: AnalyticsSource {
        .podcastSettings
    }
}
