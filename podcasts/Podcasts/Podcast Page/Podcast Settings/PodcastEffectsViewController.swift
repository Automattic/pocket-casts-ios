import PocketCastsDataModel
import PocketCastsUtils
import UIKit

class PodcastEffectsViewController: PCViewController {
    @IBOutlet var effectsTable: UITableView! {
        didSet {
            registerCells()
            effectsTable.rowHeight = UITableView.automaticDimension
        }
    }

    var playbackSpeedDebouncer: Debounce = .init(delay: 1)

    var podcast: Podcast

    private let notificationObservers = NotificationObservers()

    init(podcast: Podcast) {
        self.podcast = podcast
        super.init(nibName: "PodcastEffectsViewController", bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        title = PlayerAction.effects.title()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        changeNavTint(titleColor: nil, iconsColor: podcast.navIconTintColor(), backgroundColor: podcast.navigationBarTintColor())
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        notificationObservers.observe(Constants.Notifications.podcastColorsDownloaded) { [weak self] in self?.podcastUpdated($0) }
        notificationObservers.observe(Constants.Notifications.podcastUpdated) { [weak self] in self?.podcastUpdated($0) }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        notificationObservers.removeAll()
    }

    override func handleThemeChanged() {
        updateColors()
    }

    private func podcastUpdated(_ notification: Notification) {
        guard let uuidLoaded = notification.object as? String else { return }

        if podcast.uuid == uuidLoaded {
            if let updatedPodcast = DataManager.shared.findPodcast(uuid: podcast.uuid) {
                podcast = updatedPodcast
                updateColors()
                effectsTable.reloadData()
            }
        }
    }

    private func updateColors() {
        changeNavTint(titleColor: nil, iconsColor: podcast.navIconTintColor(), backgroundColor: podcast.navigationBarTintColor())
        effectsTable.reloadData()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        AppTheme.defaultStatusBarStyle()
    }
}

extension PodcastEffectsViewController: AnalyticsSourceProvider {
    var analyticsSource: AnalyticsSource {
        .podcastSettings
    }
}
