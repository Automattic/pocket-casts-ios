import DifferenceKit
import SwiftUI
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import UIKit
import SafariServices

class PodcastListViewController: PCViewController, ShareListDelegate {
    let gridHelper = GridHelper()
    var refreshController: FullSyncRefreshController?
    var bannerAdModel: BannerAdModel?

    /// Indicates whether the banner ad is currently animating to indicate to the collection view layout which size to use
    var isAnimatingBannerAd = false

    /// The new episodes Paper runs above the library
    var frontPageStories: [PaperStory] = []

    private var bannerTask: Task<Void, Never>? = nil

    @IBOutlet var addPodcastBtn: ThemeableButton! {
        didSet {
            addPodcastBtn.buttonTitle = L10n.podcastGridDiscoverPodcasts
            addPodcastBtn.buttonTapped = {
                Analytics.track(.podcastsListDiscoverButtonTapped)
                NavigationManager.shared.navigateTo(NavigationManager.discoverPageKey, data: nil)
            }
        }
    }

    @IBOutlet var podcastsCollectionView: UICollectionView! {
        didSet {
            registerCells()
            podcastsCollectionView.contentInsetAdjustmentBehavior = .always

            if let layout = podcastsCollectionView.collectionViewLayout as? UICollectionViewFlowLayout {
                layout.sectionHeadersPinToVisibleBounds = false
            }
        }
    }

    var gridItems = [HomeGridListItem]()
    var gridLayout: LibraryType = Settings.libraryType

    var isEditingOrder = false
    var hasReorderedItems = false
    var savedRightBarButtonItem: UIBarButtonItem?

    private var lastWillLayoutWidth: CGFloat = 0

    /// Gap below the grid (as a fraction of the bottom safe area) so its last content clears
    /// the floating tab bar / mini player. The fade fills the safe area above the gap. Only
    /// applied while the bottom fade is enabled.
    private static let bottomSpacingFraction: CGFloat = 0.2

    /// How far the fade's top extends above the bottom safe area edge while the tab bar is
    /// expanded, so it's taller and eases in earlier. Dropped to 0 when the bar collapses to
    /// its compact pill (see `updateBottomFadeOvershoot`), which needs less covering.
    private static let bottomFadeTopOvershoot: CGFloat = 9

    private lazy var bottomFadeView = ProgressiveFadeView()

    /// The fade's top constraint, kept so its constant can track the tab bar's collapsed state.
    private var bottomFadeTopConstraint: NSLayoutConstraint?

    /// Pins the grid's bottom to the view's bottom; raised by `bottomSpacingFraction` of the
    /// bottom safe area while the fade is enabled.
    @IBOutlet private var collectionViewBottomConstraint: NSLayoutConstraint!

    /// Whether the Liquid Glass bottom fade / spacing is active.
    private var isBottomFadeEnabled = false

    /// Padding kept below the grid's last row under Liquid Glass, on top of the bottom safe
    /// area, so the row still clears the floating tab bar after it expands back out.
    private static let bottomContentPadding: CGFloat = 16

    private var homeGridDataHelper = HomeGridDataHelper()

    private lazy var refreshQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1

        return queue
    }()

    var recentlyPlayedSortingTip: UIViewController?

    var searchController: PCSearchBarController!

    private lazy var mastheadRule: UIView = {
        let rule = UIView()
        rule.translatesAutoresizingMaskIntoConstraints = false
        searchController.view.addSubview(rule)
        NSLayoutConstraint.activate([
            rule.leadingAnchor.constraint(equalTo: searchController.view.leadingAnchor, constant: 16),
            rule.trailingAnchor.constraint(equalTo: searchController.view.trailingAnchor, constant: -16),
            rule.bottomAnchor.constraint(equalTo: searchController.view.bottomAnchor),
            rule.heightAnchor.constraint(equalToConstant: 1)
        ])
        return rule
    }()

    lazy var searchResultsController = SearchResultsViewController(source: .podcastsList, showLocalResults: true)

    var resultsControllerDelegate: SearchResultsDelegate {
        searchResultsController
    }

    override func viewDidLoad() {
        customRightBtn = UIBarButtonItem(image: UIImage(named: "more"), style: .plain, target: self, action: #selector(podcastOptionsTapped(_:)))
        customRightBtn?.accessibilityLabel = L10n.accessibilityMoreActions
        super.viewDidLoad()

        registerForTraitChanges([UITraitHorizontalSizeClass.self]) { (controller: PodcastListViewController, _) in
            controller.updateCustomBottomFade()
        }

        updateNavigationButtons()
        title = L10n.podcastsPlural
        setupSearchBar()
        updateMasthead()
        setupRefreshControl()

        podcastsCollectionView.prefetchDataSource = self
        podcastsCollectionView.dragDelegate = self
        podcastsCollectionView.dropDelegate = self
        podcastsCollectionView.dragInteractionEnabled = false
        podcastsCollectionView.reorderingCadence = .immediate
        updateCustomBottomFade()

        adjustSettingsForGridType()
        if !LiquidGlass.isEnabled {
            // Under Liquid Glass the mini player is a tab accessory covered by the safe area,
            // so the adjuster only ever zeroes the bottom inset back out from under
            // `updateInsets`.
            insetAdjuster.setupInsetAdjustmentsForMiniPlayer(scrollView: podcastsCollectionView)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        updateInsets()
        refreshGridItems()
        addEventObservers()
        updateNavigationButtons()

        Analytics.track(.podcastsListShown, properties: [
            "sort_order": Settings.homeFolderSortOrder,
            "badge_type": Settings.podcastBadgeType,
            "layout": Settings.libraryType,
            "number_of_podcasts": homeGridDataHelper.numberOfPodcasts,
            "number_of_folders": homeGridDataHelper.numberOfFolders,
            "hide_played_podcasts": FeatureFlag.hidePlayedPodcasts.enabled && Settings.hidePlayedPodcasts
        ])

        showRecentlyPlayedSortingTipIfNeeded()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()

        if lastWillLayoutWidth != view.bounds.width {
            lastWillLayoutWidth = view.bounds.width
            updateFlowLayoutSize()
        }
    }

    override func handleAppWillBecomeActive() {
        refreshGridItems()
        addEventObservers()
    }

    override func handleAppDidEnterBackground() {
        removeAllCustomObservers()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateDateline()

        navigationController?.navigationBar.shadowImage = UIImage()
        loadBannerAd()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        bannerTask?.cancel()
        navigationController?.navigationBar.shadowImage = nil
        removeAllCustomObservers()
        refreshQueue.cancelAllOperations()
        if isEditingOrder {
            setEditingOrder(false)
        }
    }

    private func addEventObservers() {
        addCustomObserver(ServerNotifications.podcastsRefreshed, selector: #selector(refreshGridItems))
        addCustomObserver(ServerNotifications.subscriptionStatusChanged, selector: #selector(subscriptionStatusDidChange))
        addCustomObserver(Constants.Notifications.podcastAdded, selector: #selector(refreshGridItems))
        addCustomObserver(Constants.Notifications.podcastDeleted, selector: #selector(refreshGridItems))
        addCustomObserver(Constants.Notifications.opmlImportCompleted, selector: #selector(refreshGridItems))
        addCustomObserver(ServerNotifications.syncCompleted, selector: #selector(refreshGridItems))
        addCustomObserver(Constants.Notifications.playbackTrackChanged, selector: #selector(refreshGridItems))
        addCustomObserver(Constants.Notifications.playbackEnded, selector: #selector(refreshGridItems))
        addCustomObserver(Constants.Notifications.episodeArchiveStatusChanged, selector: #selector(refreshGridItems))
        addCustomObserver(Constants.Notifications.episodePlayStatusChanged, selector: #selector(refreshGridItems))
        addCustomObserver(Constants.Notifications.manyEpisodesChanged, selector: #selector(refreshGridItems))

        addCustomObserver(Constants.Notifications.folderChanged, selector: #selector(refreshGridItems))
        addCustomObserver(Constants.Notifications.folderDeleted, selector: #selector(refreshGridItems))

        addCustomObserver(Constants.Notifications.tappedOnSelectedTab, selector: #selector(checkForScrollTap(_:)))
        addCustomObserver(Constants.Notifications.searchRequested, selector: #selector(searchRequested))
        addCustomObserver(UIApplication.significantTimeChangeNotification, selector: #selector(updateDateline))
    }

    /// Paper rules off its front page below the search field
    private func updateMasthead() {
        mastheadRule.isHidden = !Theme.shared.usesSerifText
        mastheadRule.backgroundColor = ThemeColor.primaryText01()
    }

    /// Paper dates its front page, like a newspaper
    @objc private func updateDateline() {
        guard #available(iOS 26.0, *) else { return }
        guard Theme.shared.usesSerifText else {
            navigationItem.attributedSubtitle = nil
            return
        }

        var dateline = AttributedString(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
        dateline.uiKit.font = UIFont.italicSystemFont(ofSize: 12).withDesign(.serif)
        navigationItem.attributedSubtitle = dateline
    }

    @objc private func subscriptionStatusDidChange() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            self.updateNavigationButtons()
            self.loadBannerAd()
        }
    }

    private func loadBannerAd() {
        bannerTask?.cancel()

        if SubscriptionHelper.shouldDisplayBannerAd {
            DiscoverServerHandler.shared.blazePromotion(for: .podcastList) { [weak self] promotion, shouldAnimate in
                guard let self else { return }

                if shouldAnimate {
                    self.bannerTask = Task { [weak self] in
                        try? await Task.sleep(for: .seconds(2))
                        await MainActor.run {
                            self?.setupBannerAd(promotion: promotion, shouldAnimate: true)
                        }
                    }
                } else {
                    self.setupBannerAd(promotion: promotion, shouldAnimate: false)
                }
            }
        } else {
            if bannerAdModel != nil {
                bannerAdModel = nil
                UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
                    self.isAnimatingBannerAd = false
                } completion: { _ in
                    self.podcastsCollectionView.performBatchUpdates({
                        self.podcastsCollectionView.collectionViewLayout.invalidateLayout()
                    })
                }
            }
        }
    }

    private func updateNavigationButtons() {
        let folderImage = UIImage(named: "folder-create")
        let folderButton = UIBarButtonItem(image: folderImage, style: .plain, target: self, action: #selector(createFolderTapped(_:)))
        folderButton.accessibilityLabel = L10n.folderCreateNew
        navigationItem.leftBarButtonItem = folderButton
        extraRightButtons = []
    }

    @objc private func checkForScrollTap(_ notification: Notification) {
        let topOffset = -PCSearchBarController.defaultHeight - view.safeAreaInsets.top
        if let index = notification.object as? Int, index == tabBarItem.tag, podcastsCollectionView.contentOffset.y.rounded(.down) > topOffset.rounded(.down) {
            podcastsCollectionView.setContentOffset(CGPoint(x: -horizontalMargin, y: topOffset), animated: true)
        } else {
            // When double-tapping on tab bar, dismiss the search if already active
            // else give focus to the search field
            if searchController.cancelButtonShowing {
                searchController.cancelTapped(self)
            } else {
                searchController.searchTextField.becomeFirstResponder()
            }
        }
    }

    @objc private func searchRequested() {
        let topOffset = view.safeAreaInsets.top
        podcastsCollectionView.setContentOffset(CGPoint(x: 0, y: -searchController.view.bounds.height - topOffset), animated: false)
        searchController.searchTextField.becomeFirstResponder()
    }

    private var horizontalMargin: CGFloat {
        Settings.libraryType == .list ? 0 : 16
    }

    private func updateInsets() {
        let currentInsets = podcastsCollectionView.contentInset
        let bottom = LiquidGlass.isEnabled ? Self.bottomContentPadding : currentInsets.bottom
        podcastsCollectionView.contentInset = UIEdgeInsets(top: currentInsets.top, left: horizontalMargin, bottom: bottom, right: horizontalMargin)
    }

    private func adjustSettingsForGridType() {
        updateInsets()
        gridHelper.configureLayout(collectionView: podcastsCollectionView)
        if let themeableCollectionView = podcastsCollectionView as? ThemeableCollectionView {
            themeableCollectionView.style = .primaryUi02
        }
    }

    /// Re-evaluates whether the custom bottom fade should be active for the current traits
    /// and toggles it. Called on load and on trait changes so the fade follows the horizontal
    /// size class (e.g. an iPhone app resized on iPad / Mac).
    ///
    /// Scoped to iOS 26 only — a stopgap until iOS 27 is expected to render the system
    /// scroll edge effect acceptably over the grid.
    private func updateCustomBottomFade() {
        guard isViewLoaded else { return }
        if #available(iOS 26, *) { // Only on iOS 26 for now
            if #unavailable(iOS 27) {
                setCustomBottomFadeEnabled(LiquidGlass.isEnabled && traitCollection.horizontalSizeClass == .compact)
            }
        }
    }

    /// Enables or disables a soft progressive fade edge at the bottom of the grid under
    /// Liquid Glass on iPhone.
    ///
    /// The system scroll edge effect washes out over the colorful artwork grid, hurting the
    /// readability of the floating tab bar / mini player. Instead we leave a gap below the
    /// grid (see `updateBottomSpacing`) and draw a fade overlay that dissolves the artwork
    /// into the grid's background for a consistently visible soft edge.
    ///
    /// Disabling restores the default layout and the system scroll edge effect.
    @available(iOS 26, *)
    private func setCustomBottomFadeEnabled(_ enabled: Bool) {
        guard enabled != isBottomFadeEnabled else { return }
        isBottomFadeEnabled = enabled

        guard enabled else {
            bottomFadeView.isHidden = true
            collectionViewBottomConstraint.constant = 0
            podcastsCollectionView.bottomEdgeEffect.isHidden = false
            return
        }

        installBottomFadeViewIfNeeded()
        bottomFadeView.isHidden = false
        updateBottomFadeOvershoot()

        // Size the gap below the grid and paint the exposed strip in the grid's own
        // background color so the fade dissolves into it seamlessly.
        updateBottomSpacing()
        (view as? ThemeableView)?.style = .primaryUi02

        podcastsCollectionView.bottomEdgeEffect.isHidden = true
        updateBottomFadeColor()
    }

    /// Adds the fade overlay to the hierarchy the first time the fade is enabled, spanning
    /// from the top of the bottom safe area to the grid's bottom edge. Later toggles just
    /// show/hide it.
    private func installBottomFadeViewIfNeeded() {
        guard bottomFadeView.superview == nil else { return }

        bottomFadeView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomFadeView)
        // Start a bit above the bottom safe area (where the floating bar begins) so the fade
        // is taller and eases in earlier. The overshoot is dropped when the bar collapses.
        let topConstraint = bottomFadeView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -Self.bottomFadeTopOvershoot)
        bottomFadeTopConstraint = topConstraint
        NSLayoutConstraint.activate([
            bottomFadeView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomFadeView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topConstraint,
            bottomFadeView.bottomAnchor.constraint(equalTo: podcastsCollectionView.bottomAnchor)
        ])
    }

    /// The fade overshoots above the safe area only while the tab bar is expanded. When it
    /// collapses to its compact pill there's less bar to cover, so drop the overshoot.
    func updateBottomFadeOvershoot() {
        guard isBottomFadeEnabled, let bottomFadeTopConstraint else { return }
        let minimized = (tabBarController as? MainTabBarController)?.isTabBarMinimized ?? false
        let constant = -(minimized ? 0 : Self.bottomFadeTopOvershoot)
        guard bottomFadeTopConstraint.constant != constant else { return }
        bottomFadeTopConstraint.constant = constant
    }

    /// Sizes the gap below the grid as a fraction of the current bottom safe area, so it
    /// keeps clearing the floating bar / mini player.
    private func updateBottomSpacing() {
        guard isBottomFadeEnabled else { return }
        collectionViewBottomConstraint.constant = max(16, view.safeAreaInsets.bottom * Self.bottomSpacingFraction)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateFlowLayoutSize()
        updateBottomSpacing()
    }

    /// Fades the grid into its own background color, so the artwork dissolves cleanly
    /// behind the floating bar in both themes.
    private func updateBottomFadeColor() {
        guard LiquidGlass.isEnabled else { return }
        bottomFadeView.setColor(ThemeColor.primaryUi02())
    }

    /// Runs the stories right away, and again once any missing standfirsts arrive
    private func updateFrontPage(_ stories: [PaperStory]) {
        var stories = stories
        for index in stories.indices {
            let episode = DataManager.shared.findEpisode(uuid: stories[index].id)
            stories[index].standfirst = episode.flatMap(PaperStandfirsts.shared.standfirst(for:))
        }
        if frontPageStories != stories {
            frontPageStories = stories
            podcastsCollectionView.reloadData()
        }

        for story in stories where story.standfirst == nil {
            Task { [weak self] in
                guard let standfirst = await PaperStandfirsts.shared.loadStandfirst(episodeUuid: story.id, podcastUuid: story.podcastUuid),
                      let self, let index = frontPageStories.firstIndex(where: { $0.id == story.id }) else { return }

                frontPageStories[index].standfirst = standfirst
                podcastsCollectionView.reloadData()
            }
        }
    }

    @objc func refreshGridItems() {
        refreshQueue.cancelAllOperations()
        refreshQueue.addOperation { [weak self] in
            guard let strongSelf = self else { return }

            let oldData = strongSelf.gridItems
            let hiddenPodcastUuids = Settings.hiddenPodcastUuids()
            var newData = HomeGridDataHelper.gridListItems(orderedBy: Settings.homeFolderSortOrder, badgeType: Settings.podcastBadgeType, hiddenPodcastUuids: hiddenPodcastUuids)

            if newData.isEmpty, hiddenPodcastUuids.isEmpty {
                newData = [HomeGridListItem.empty]
            }

            let stories = Theme.shared.usesSerifText ? PaperStory.latest() : []

            DispatchQueue.main.sync {
                defer { strongSelf.updateFrontPage(stories) }

                if strongSelf.gridLayout != Settings.libraryType {
                    strongSelf.gridItems = newData
                    strongSelf.podcastsCollectionView.reloadData()
                    strongSelf.gridLayout = Settings.libraryType
                } else {
                    let stagedSet = StagedChangeset(source: oldData, target: newData)
                    strongSelf.podcastsCollectionView.reload(using: stagedSet, setData: { data in
                        strongSelf.gridItems = data
                    })
                }
                strongSelf.foldersCoordinator.showUpsellIfNeeded(from: strongSelf)
            }
        }
    }

    private lazy var foldersCoordinator: FoldersCoordinator = {
        return FoldersCoordinator()
    }()

    func showSuggestedFolders() {
        foldersCoordinator.showSuggestedFolders(from: self)
    }

    @objc private func createFolderTapped(_ sender: UIBarButtonItem) {
        foldersCoordinator.startFolderCreationFlow(from: self)
    }

    @objc private func podcastOptionsTapped(_ sender: UIBarButtonItem) {
        let optionsPicker = OptionsPicker(title: nil)

        let sortOption = Settings.homeFolderSortOrder
        let sortAction = OptionAction(label: L10n.sortBy, secondaryLabel: sortOption.description, icon: "podcast-sort") {
            Analytics.track(.podcastsListModalOptionTapped, properties: ["option": "sort_by"])
        }
        sortAction.submenu = { [weak self] in self?.makeSortOrderOptionsPicker() }
        optionsPicker.addAction(action: sortAction)

        let largeGridAction = OptionAction(label: L10n.podcastsLargeGrid, icon: "podcastlist_largegrid", selected: Settings.libraryType == .threeByThree) { [weak self] in
            Settings.libraryType = .threeByThree
            self?.gridTypeChanged()
            Analytics.track(.podcastsListModalOptionTapped, properties: ["option": "layout"])
            Analytics.track(.podcastsListLayoutChanged, properties: ["layout": LibraryType.threeByThree])
        }
        let smallGridAction = OptionAction(label: L10n.podcastsSmallGrid, icon: "podcastlist_smallgrid", selected: Settings.libraryType == .fourByFour) { [weak self] in
            Settings.libraryType = .fourByFour
            self?.gridTypeChanged()
            Analytics.track(.podcastsListModalOptionTapped, properties: ["option": "layout"])
            Analytics.track(.podcastsListLayoutChanged, properties: ["layout": LibraryType.fourByFour])
        }
        let listGridAction = OptionAction(label: L10n.podcastsList, icon: "podcastlist_listview", selected: Settings.libraryType == .list) { [weak self] in
            Settings.libraryType = .list
            self?.gridTypeChanged()
            Analytics.track(.podcastsListModalOptionTapped, properties: ["option": "layout"])
            Analytics.track(.podcastsListLayoutChanged, properties: ["layout": LibraryType.list])
        }
        optionsPicker.addSegmentedAction(name: L10n.podcastsLayout, icon: "podcastlist_largegrid", actions: [largeGridAction, smallGridAction, listGridAction])

        let badgeType = Settings.podcastBadgeType
        let badgesAction = OptionAction(label: L10n.podcastsBadges, secondaryLabel: badgeType.description, icon: "badges") {
            Analytics.track(.podcastsListModalOptionTapped, properties: ["option": "badges"])
        }
        badgesAction.submenu = { [weak self] in self?.makeBadgeOptionsPicker() }
        optionsPicker.addAction(action: badgesAction)

        if FeatureFlag.hidePlayedPodcasts.enabled {
            let playedPodcastsAction = OptionAction(label: L10n.podcastsPlayedPodcasts, secondaryLabel: playedPodcastsLabel(hide: Settings.hidePlayedPodcasts), icon: "eye") {
                Analytics.track(.podcastsListModalOptionTapped, properties: ["option": "played_podcasts"])
            }
            playedPodcastsAction.submenu = { [weak self] in self?.makePlayedPodcastsOptionsPicker() }
            optionsPicker.addAction(action: playedPodcastsAction)
        }

        // Share Podcasts lists every followed podcast, including the ones Played Podcasts hides,
        // so it depends on the library and not on what the grid shows.
        if DataManager.shared.podcastCount() > 0 {
            let shareAction = OptionAction(label: L10n.podcastsShare, icon: "podcast-share") {
                let shareController = SharePodcastsViewController()
                shareController.delegate = self
                let navController = SJUIUtils.navController(for: shareController)
                self.present(navController, animated: true, completion: nil)
                Analytics.track(.podcastsListModalOptionTapped, properties: ["option": "share"])
            }
            optionsPicker.addAction(action: shareAction)
        }

        // Edit Podcasts reorders the grid, so it needs something on it.
        if gridItems.contains(where: { !$0.isEmpty }) {
            let editAction = OptionAction(label: L10n.podcastsEdit, icon: "filter_manual_episode_order") { [weak self] in
                self?.setEditingOrder(true)
                Analytics.track(.podcastsListModalOptionTapped, properties: ["option": "edit"])
            }
            optionsPicker.addAction(action: editAction)
        }

        optionsPicker.present(from: self)

        Analytics.track(.podcastsListOptionsButtonTapped)
    }

    // MARK: - ShareListDelegate

    func shareUrlAvailable(_ shareUrl: String, listName: String) {
        SharingHelper.shared.shareLinkToPodcastList(name: listName, url: shareUrl, fromController: self, barButtonItem: customRightBtn, completionHandler: nil)
    }

    func itemCount() -> Int {
        gridItems.count
    }

    func itemAt(indexPath: IndexPath) -> HomeGridListItem? {
        gridItems[safe: indexPath.row]
    }

    func gridTypeChanged() {
        podcastsCollectionView.reloadData()
        adjustSettingsForGridType()
    }

    private func makeBadgeOptionsPicker() -> OptionsPicker {
        let options = OptionsPicker(title: L10n.podcastsBadges.localizedUppercase)

        let badgeOption = Settings.podcastBadgeType

        let badgeOffAction = OptionAction(label: BadgeType.off.description, selected: badgeOption == .off) { [weak self] in
            guard let strongSelf = self else { return }

            Settings.podcastBadgeType = .off
            strongSelf.refreshGridItems()
            Analytics.track(.podcastsListBadgesChanged, properties: ["type": BadgeType.off])
        }
        options.addAction(action: badgeOffAction)

        let latestEpisodeAction = OptionAction(label: BadgeType.allUnplayed.description, selected: badgeOption == .allUnplayed) { [weak self] in
            guard let strongSelf = self else { return }

            Settings.podcastBadgeType = .allUnplayed
            strongSelf.refreshGridItems()
            Analytics.track(.podcastsListBadgesChanged, properties: ["type": BadgeType.allUnplayed])
        }
        options.addAction(action: latestEpisodeAction)

        let unplayedCountAction = OptionAction(label: BadgeType.latestEpisode.description, selected: badgeOption == .latestEpisode) { [weak self] in
            guard let strongSelf = self else { return }

            Settings.podcastBadgeType = .latestEpisode
            strongSelf.refreshGridItems()
            Analytics.track(.podcastsListBadgesChanged, properties: ["type": BadgeType.latestEpisode])
        }
        options.addAction(action: unplayedCountAction)

        return options
    }

    private func makePlayedPodcastsOptionsPicker() -> OptionsPicker {
        let options = OptionsPicker(title: L10n.podcastsPlayedPodcasts.localizedUppercase, description: L10n.podcastsPlayedPodcastsDescription)

        for hide in [false, true] {
            let action = OptionAction(label: playedPodcastsLabel(hide: hide), selected: Settings.hidePlayedPodcasts == hide) { [weak self] in
                Settings.hidePlayedPodcasts = hide
                self?.refreshGridItems()
                Analytics.track(.podcastsListPlayedPodcastsChanged, properties: ["hide": hide])
            }
            options.addAction(action: action)
        }

        return options
    }

    private func playedPodcastsLabel(hide: Bool) -> String {
        hide ? L10n.podcastsPlayedPodcastsHide : L10n.podcastsPlayedPodcastsShow
    }

    override func handleThemeChanged() {
        super.handleThemeChanged()
        updateDateline()
        updateMasthead()
        refreshGridItems()
        podcastsCollectionView.reloadData()
        updateBottomFadeColor()
    }

    private func setupBannerAd(promotion: BlazePromotion, shouldAnimate: Bool) {
        guard SubscriptionHelper.shouldDisplayBannerAd else {
            return
        }
        bannerAdModel = BannerAdModel(promotion: promotion) {
            UIApplication.shared.openSafariVCIfPossible(promotion.urlApple)
        }
        isAnimatingBannerAd = shouldAnimate

        if shouldAnimate {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
                self.isAnimatingBannerAd = false
            } completion: { _ in
                self.podcastsCollectionView.performBatchUpdates({
                    self.podcastsCollectionView.collectionViewLayout.invalidateLayout()
                })
            }
        } else {
            podcastsCollectionView.performBatchUpdates({
                podcastsCollectionView.collectionViewLayout.invalidateLayout()
            })
        }
    }
}

// MARK: - Refresh Control

extension PodcastListViewController {
    func setupRefreshControl() {
        let controller = FullSyncRefreshController(source: .podcastsList)
        podcastsCollectionView.refreshControl = controller.refreshControl
        self.refreshController = controller
    }
}

// MARK: - Podcast list

extension PodcastListViewController: AnalyticsSourceProvider {
    var analyticsSource: AnalyticsSource {
        .podcastsList
    }
}
