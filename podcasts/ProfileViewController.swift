import Combine
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import UIKit
import SwiftUI

class ProfileViewController: PCViewController, UITableViewDataSource, UITableViewDelegate {
    private var refreshController: FullSyncRefreshController?

    @IBOutlet var footerView: UIView!
    @IBOutlet var alertIcon: UIImageView!
    @IBOutlet var lastRefreshTime: ThemeableLabel! {
        didSet {
            lastRefreshTime.style = .primaryText02
            lastRefreshTime.font = UIFont.font(with: .subheadline, maxSizeCategory: .accessibilityMedium)
            lastRefreshTime.adjustsFontForContentSizeCategory = true
        }
    }
    @IBOutlet var refreshButtonContainer: UIView!

    private var refreshButtonTitle: String = L10n.refreshNow {
        didSet {
            updateRefreshButton()
        }
    }

    private var isRefreshAnimating: Bool = false {
        didSet {
            updateRefreshButton()
        }
    }

    private var refreshButtonHostingController: UIHostingController<AnyView>?

    private func setupRefreshButton() {
        updateRefreshButton()
        if let hostingController = refreshButtonHostingController {
            hostingController.sizingOptions = .intrinsicContentSize
            addChild(hostingController)
            refreshButtonContainer.addSubview(hostingController.view)
            hostingController.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                hostingController.view.topAnchor.constraint(equalTo: refreshButtonContainer.topAnchor),
                hostingController.view.bottomAnchor.constraint(equalTo: refreshButtonContainer.bottomAnchor),
                hostingController.view.centerXAnchor.constraint(equalTo: refreshButtonContainer.centerXAnchor),
                hostingController.view.leadingAnchor.constraint(greaterThanOrEqualTo: refreshButtonContainer.leadingAnchor),
                hostingController.view.trailingAnchor.constraint(lessThanOrEqualTo: refreshButtonContainer.trailingAnchor)
            ])
            hostingController.didMove(toParent: self)
        }
    }

    private func updateRefreshButton() {
        let refreshButton = ProfileRefreshButton(
            title: refreshButtonTitle,
            isAnimating: isRefreshAnimating,
            action: { [weak self] in
                self?.refreshTapped()
            }
        ).setupDefaultEnvironment()

        if let hostingController = refreshButtonHostingController {
            hostingController.rootView = AnyView(refreshButton)
        } else {
            let hostingController = UIHostingController(rootView: AnyView(refreshButton))
            hostingController.view.backgroundColor = .clear
            self.refreshButtonHostingController = hostingController
        }
    }

    @IBOutlet var plusInfoView: PlusLockedInfoView! {
        didSet {
            plusInfoView.isHidden = Settings.plusInfoDismissedOnProfile || SubscriptionHelper.hasActiveSubscription()
            plusInfoView.delegate = self
        }
    }

    var promoCode: String? {
        didSet {
            showPromotionViewController(promoCode: promoCode)
        }
    }

    var promoRedeemedMessage: String?
    private let settingsCellId = "SettingsCell"
    private let endOfYearPromptCell = "EndOfYearPromptCell"

    enum TableRow { case informationalBanner, kidsProfile, referralsClaim, allStats, downloaded, starred, listeningHistory, help, uploadedFiles, endOfYearPrompt, bookmarks, playback2026Banner }

    private lazy var informationalBannerCoordinator: InformationalBannerViewCoordinator = {
        let viewModel = InformationalBannerViewModel(bannerType: .profile)
        return InformationalBannerViewCoordinator(viewModel: viewModel)
    }()

    @IBOutlet var profileTable: UITableView! {
        didSet {
            profileTable.register(UINib(nibName: "TopLevelSettingsCell", bundle: nil), forCellReuseIdentifier: settingsCellId)
            profileTable.register(EndOfYearPromptCell.self, forCellReuseIdentifier: endOfYearPromptCell)
            profileTable.register(Playback2026BannerCell.self, forCellReuseIdentifier: Playback2026BannerCell.identifier)
            profileTable.register(KidsProfileBannerTableCell.self, forCellReuseIdentifier: KidsProfileBannerTableCell.identifier)
            profileTable.register(ReferralsClaimBannerTableCell.self, forCellReuseIdentifier: ReferralsClaimBannerTableCell.identifier)
            profileTable.register(InformationalProfileBannerCell.self, forCellReuseIdentifier: InformationalProfileBannerCell.identifier)
        }
    }

    // MARK: - Profile Header
    private lazy var headerViewModel: ProfileHeaderViewModel = {
        let viewModel = ProfileHeaderViewModel(navigationController: navigationController)

        // Listen for view size changes and update the header view cell if needed
        viewModel.viewContentSizeChanged = { [weak self] in
            self?.profileTable.reloadData()
        }

        return viewModel
    }()

    private lazy var headerView: UIView = {
        let headerView = ProfileHeaderView(viewModel: headerViewModel)

        let view = headerView.themedUIView
        view.backgroundColor = .clear

        return view
    }()

    private var cancellables = Set<AnyCancellable>()

    private lazy var whatsNewButton: UIBarButtonItem = {
        let button = UIBarButtonItem(image: UIImage(named: "whatsnew_inbox"), style: .plain, target: self, action: #selector(whatsNewTapped))
        button.accessibilityLabel = L10n.whatsNew
        button.accessibilityIdentifier = "What's New"
        return button
    }()

    // MARK: - View Events

    override func viewDidLoad() {
        customRightBtn = UIBarButtonItem(image: UIImage(named: "profile-settings"), style: .plain, target: self, action: #selector(settingsTapped))
        customRightBtn?.accessibilityLabel = L10n.accessibilityProfileSettings
        customRightBtn?.accessibilityIdentifier = "Settings"
        if FeatureFlag.whatsNewFeed.enabled {
            extraRightButtons = [whatsNewButton]
            updateWhatsNewButton()
        }

        super.viewDidLoad()

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: ProfileViewController, _) in
            controller.updateFooterFrame()
        }

        navigationItem.title = L10n.profile

        profileTable.tableFooterView = footerView

        setupRefreshButton()
        updateDisplayedData()
        updateRefreshFooterColors()
        updateFooterFrame()
        setupRefreshControl()
        insetAdjuster.setupInsetAdjustmentsForMiniPlayer(scrollView: profileTable)
        observeWhatsNewFeed()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        updateDisplayedData()
        updateWhatsNewButton()
        checkPlayback2026Eligibility()

        Analytics.track(.profileShown)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        addCustomObserver(ServerNotifications.podcastsRefreshed, selector: #selector(refreshComplete))
        addCustomObserver(Constants.Notifications.podcastAdded, selector: #selector(handleDataChangedNotification))
        addCustomObserver(Constants.Notifications.podcastDeleted, selector: #selector(handleDataChangedNotification))
        addCustomObserver(ServerNotifications.podcastRefreshFailed, selector: #selector(refreshComplete))
        addCustomObserver(ServerNotifications.podcastRefreshThrottled, selector: #selector(refreshComplete))
        addCustomObserver(ServerNotifications.syncCompleted, selector: #selector(refreshComplete))
        addCustomObserver(ServerNotifications.syncFailed, selector: #selector(refreshComplete))
        addCustomObserver(ServerNotifications.subscriptionStatusChanged, selector: #selector(handleDataChangedNotification))
        addCustomObserver(.userLoginDidChange, selector: #selector(handleDataChangedNotification))
        addCustomObserver(.serverUserWillBeSignedOut, selector: #selector(handleDataChangedNotification))
        addCustomObserver(.whatsNewDismissed, selector: #selector(whatsNewDismissed))
        addCustomObserver(EndOfYear.eoyEligibilityDidChange, selector: #selector(handleDataChangedNotification))
        addCustomObserver(ServerNotifications.iapProductsUpdated, selector: #selector(refreshReferrals))
        addCustomObserver(.referralURLChanged, selector: #selector(refreshReferrals))

        addCustomObserver(Constants.Notifications.tappedOnSelectedTab, selector: #selector(checkForScrollTap(_:)))
        if promoRedeemedMessage != nil {
            updateDisplayedData()
            showPromotionRedeemedAcknowledgement()
            promoRedeemedMessage = nil
        }

        if EndOfYear.isEligible {
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.profileSeen)
        }

        whatsNewDismissed()
        markWhatsNewFeedAsSeenIfOnScreen()

        if FeatureFlag.cancelSubscriptionSurvey.enabled,
           SyncManager.isUserLoggedIn(),
           SubscriptionHelper.hasCancelledSubscription,
           !Settings.subscriptionCancelledSurveyShown {
            let controller = CancelSubscriptionSurveyViewModel.make()
            present(controller, animated: true)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        removeAllCustomObservers()
    }

    override func handleThemeChanged() {
        updateRefreshFooterColors()
        updateWhatsNewButton()
    }

    private func updateRefreshFooterColors() {
        alertIcon.tintColor = ThemeColor.primaryIcon02()
    }

    // MARK: - Actions

    @objc private func checkForScrollTap(_ notification: Notification) {
        if let index = notification.object as? Int, index == tabBarItem.tag, profileTable.contentOffset.y > 0 {
            profileTable.setContentOffset(CGPoint.zero, animated: true)
        }
    }

    @objc private func settingsTapped() {
        Analytics.track(.profileSettingsButtonTapped)

        let settingsController = SettingsViewController()
        navigationController?.pushViewController(settingsController, animated: true)
    }

    @objc private func whatsNewTapped() {
        let feedViewController = WhatsNewFeedViewController(viewModel: WhatsNewFeedViewModel())
        navigationController?.pushViewController(feedViewController, animated: true)
    }

    private func refreshTapped() {
        Analytics.track(.profileRefreshButtonTapped)

        isRefreshAnimating = true
        lastRefreshTime.text = L10n.refreshing
        RefreshManager.shared.refreshPodcasts(isUserInitiated: true)
    }

    // MARK: - Data Updates

    @objc private func refreshComplete() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            self.isRefreshAnimating = false
            self.updateLastRefreshDetails()
            self.checkPlayback2026Eligibility()
        }
    }

    private func checkPlayback2026Eligibility() {
        guard Playback2026.isAvailable, !Playback2026.isEligible else { return }
        Task {
            if await Playback2026.checkEligibility() {
                updateDisplayedData()
            }
        }
    }

    @objc private func handleDataChangedNotification() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            self.updateDisplayedData()
        }
    }

    private func updateDisplayedData() {
        // Update the new header's data
        headerViewModel.update()

        updateLastRefreshDetails()
        plusInfoView.isHidden = Settings.plusInfoDismissedOnProfile || SubscriptionHelper.hasActiveSubscription()
        updateFooterFrame()
        refreshTableData()
    }

    private func updateLastRefreshDetails() {
        if ReferralsCoordinator.shared.areReferralsAvailableToSend {
            navigationItem.leftBarButtonItem = referralsButton
        } else {
            navigationItem.leftBarButtonItem = nil
        }

        if !ServerSettings.lastRefreshSucceeded() || !ServerSettings.lastSyncSucceeded() {
            lastRefreshTime.text = !ServerSettings.lastRefreshSucceeded() ? L10n.refreshFailed : L10n.syncFailed
            refreshButtonTitle = L10n.tryAgain
            alertIcon.isHidden = false
        } else if let lastUpdateTime = ServerSettings.lastRefreshEndTime() {
            refreshButtonTitle = L10n.refreshNow
            if abs(lastUpdateTime.timeIntervalSinceNow) > 2.days {
                lastRefreshTime.text = L10n.profileLastAppRefresh(TimeFormatter.shared.appleStyleElapsedString(date: lastUpdateTime))
                alertIcon.isHidden = false
            } else {
                lastRefreshTime.text = L10n.refreshPreviousRun(TimeFormatter.shared.appleStyleElapsedString(date: lastUpdateTime))
                alertIcon.isHidden = true
            }
        } else {
            refreshButtonTitle = L10n.refreshNow
            lastRefreshTime.text = L10n.refreshPreviousRun(L10n.timeFormatNever)
            alertIcon.isHidden = false
        }
    }

    // MARK: - UITableView

    func numberOfSections(in tableView: UITableView) -> Int {
        tableData.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        tableData[section].count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = tableData[indexPath.section][indexPath.row]

        guard row != .endOfYearPrompt else {
            return tableView.dequeueReusableCell(withIdentifier: endOfYearPromptCell, for: indexPath) as! EndOfYearPromptCell
        }

        guard row != .playback2026Banner else {
            return tableView.dequeueReusableCell(withIdentifier: Playback2026BannerCell.identifier, for: indexPath) as! Playback2026BannerCell
        }

        if row == .informationalBanner {
            let cell = tableView.dequeueReusableCell(withIdentifier: InformationalProfileBannerCell.identifier, for: indexPath) as! InformationalProfileBannerCell
            cell.onCloseBannerTap = { [weak self] cell in
                if let cell, let indexPath = tableView.indexPath(for: cell) {
                    self?.tableData[indexPath.section].remove(at: indexPath.row)
                    tableView.deleteRows(at: [indexPath], with: .fade)
                }
            }
            return cell
        }

        if row == .kidsProfile {
            let cell = tableView.dequeueReusableCell(withIdentifier: KidsProfileBannerTableCell.identifier, for: indexPath) as! KidsProfileBannerTableCell
            cell.onCloseButtonTap = { [weak self] cell in
                if let cell, let indexPath = tableView.indexPath(for: cell) {
                    self?.tableData[indexPath.section].remove(at: indexPath.row)
                    tableView.deleteRows(at: [indexPath], with: .fade)
                }
            }
            cell.onRequestEarlyAccessTap = { [weak self] _ in
                let viewModel = KidsProfileSheetViewModel()
                let hostViewController = KidsProfileSheetHost(viewModel: viewModel)
                self?.present(hostViewController, animated: true)
            }
            return cell
        }

        if row == .referralsClaim {
            let cell = tableView.dequeueReusableCell(withIdentifier: ReferralsClaimBannerTableCell.identifier, for: indexPath) as! ReferralsClaimBannerTableCell
            return cell
        }

        let cell = tableView.dequeueReusableCell(withIdentifier: settingsCellId, for: indexPath) as! TopLevelSettingsCell

        cell.settingsImage.tintColor = ThemeColor.primaryIcon01()
        cell.settingsLabel.setLetterSpacing(-0.01)
        cell.separatorInset = .zero

        switch row {
        case .informationalBanner:
            return InformationalProfileBannerCell()
        case .playback2026Banner:
            return Playback2026BannerCell()
        case .kidsProfile:
            return KidsProfileBannerTableCell()
        case .referralsClaim:
            return ReferralsClaimBannerTableCell()
        case .allStats:
            cell.settingsImage.image = UIImage(named: "profile-stats")
            cell.settingsLabel.text = L10n.settingsStats
        case .downloaded:
            cell.settingsImage.image = UIImage(named: "profile-download")
            cell.settingsLabel.text = L10n.downloads
        case .uploadedFiles:
            cell.settingsImage.image = UIImage(named: "profile_files")
            cell.settingsLabel.text = L10n.files
        case .starred:
            cell.settingsImage.image = UIImage(named: "profile-star")
            cell.settingsLabel.text = L10n.statusStarred
        case .listeningHistory:
            cell.settingsImage.image = UIImage(named: "profile-history")
            cell.settingsLabel.text = L10n.listeningHistory
        case .help:
            cell.settingsImage.image = UIImage(named: "profile-help")
            cell.settingsLabel.text = L10n.settingsHelp
        case .endOfYearPrompt:
            return EndOfYearPromptCell()
        case .bookmarks:
            cell.settingsImage.image = UIImage(named: "bookmarks-profile")
            cell.settingsLabel.text = L10n.bookmarks
        }

        return cell
    }

    func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool {
        let row = tableData[indexPath.section][indexPath.row]
        return row != .kidsProfile && row != .informationalBanner
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        let row = tableData[indexPath.section][indexPath.row]
        if row == .kidsProfile {
            Analytics.track(.kidsProfileBannerSeen)
        }
        if row == .referralsClaim {
            Analytics.track(.referralPassBannerShown)
        }
        if row == .endOfYearPrompt {
            Analytics.track(.endOfYearProfileCardShown, properties: ["current_year": EndOfYear.currentYear.literalValue])
        }
        if row == .playback2026Banner {
            Playback2026Analytics.track(.endOfYearProfileCardShown)
        }
    }

    func tableView(_ tableView: UITableView, estimatedHeightForRowAt indexPath: IndexPath) -> CGFloat {
        let row = tableData[indexPath.section][indexPath.row]
        switch row {
        case .informationalBanner:
            return 160
        default:
            return 70
        }
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return UITableView.automaticDimension
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        let row = tableData[indexPath.section][indexPath.row]
        if row == .playback2026Banner {
            Playback2026Analytics.track(.endOfYearProfileCardTapped)
        }
        navigateToRow(row)
    }

    func navigateToRow(_ row: TableRow, source: String? = nil) {
        switch row {
        case .kidsProfile, .informationalBanner:
            break
        case .referralsClaim:
            dismiss(animated: true)
            ReferralsCoordinator.shared.startClaimFlow(from: self) { [weak self] in
                self?.profileTable.reloadData()
            }
        case .allStats:
            let statsViewController = StatsViewController()
            navigationController?.pushViewController(statsViewController, animated: true)
        case .downloaded:
            let downloadController = DownloadsViewController()
            navigationController?.pushViewController(downloadController, animated: true)
        case .uploadedFiles:
            let uploadedController = UploadedViewController()
            navigationController?.pushViewController(uploadedController, animated: true)
        case .starred:
            let starredController = StarredViewController()
            navigationController?.pushViewController(starredController, animated: true)
        case .listeningHistory:
            let historyController = ListeningHistoryViewController()
            navigationController?.pushViewController(historyController, animated: true)
        case .help:
            dismiss(animated: true)
            let navController = SJUIUtils.navController(for: OnlineSupportController(), themeOverride: .light)
            present(navController, animated: true, completion: nil)
        case .endOfYearPrompt:
            dismiss(animated: true)
            Analytics.track(.endOfYearProfileCardTapped, properties: ["current_year": EndOfYear.currentYear.literalValue])
            if let endOfYear = (tabBarController as? MainTabBarController)?.endOfYear {
                endOfYear.showStories(in: self, from: .profile)
            } else {
                //Show warning that playback is not available
                let alert = UIAlertController(title: L10n.playbackNotAvailable, message: L10n.pleaseTryAgainLater, preferredStyle: .alert)
                present(alert, animated: true)
            }
        case .bookmarks:
            let bookmarksController = BookmarksProfileListController()
            navigationController?.pushViewController(bookmarksController, animated: true)
        case .playback2026Banner:
            var eventSource: Playback2026Analytics.Source = .profile
            if let source, let sourceEnum = Playback2026Analytics.Source(rawValue: source) {
                eventSource = sourceEnum
            }
            Playback2026.start(from: self, source: eventSource)
        }
    }

    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        18
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        headerView
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return headerViewModel.contentSize?.height ?? UITableView.automaticDimension
    }

    private var tableData: [[ProfileViewController.TableRow]] = []

    private func refreshTableData() {
        var data: [[ProfileViewController.TableRow]]
        data = [[.allStats, .downloaded, .uploadedFiles, .starred, .bookmarks, .listeningHistory, .help]]

        if EndOfYear.isEndOfYearActive, EndOfYear.isEligible {
            data[0].insert(.endOfYearPrompt, at: 0)
        }

        if FeatureFlag.kidsProfile.enabled && !Settings.shouldHideBanner {
            data[0].insert(.kidsProfile, at: 0)
        }

        if ReferralsCoordinator.shared.isReferralAvailableToClaim {
            data[0].insert(.referralsClaim, at: 0)
        }

        if informationalBannerCoordinator.shouldShowBanner() {
            data[0].insert(.informationalBanner, at: 0)
        }

        if Playback2026.isAvailable, Playback2026.isEligible {
            data[0].insert(.playback2026Banner, at: 0)
        }

        tableData = data
        profileTable.reloadData()
    }

    private func updateFooterFrame() {
        footerView.setNeedsLayout()
        footerView.layoutIfNeeded()

        let targetSize = CGSize(width: profileTable.bounds.width, height: UIView.layoutFittingCompressedSize.height)
        let height = footerView.systemLayoutSizeFitting(targetSize, withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height

        footerView.frame = CGRect(x: footerView.frame.minX, y: footerView.frame.minY, width: footerView.frame.width, height: height)
        profileTable.tableFooterView = footerView
    }

    // MARK: - What's New Autoplay flow

    @objc private func whatsNewDismissed() {
        showGeneralSettingsIfNeeded()
        showHeadphoneControlsFromWhatsNew()
    }

    private func showGeneralSettingsIfNeeded() {
        if AnnouncementFlow.current == .autoPlay {
            let generalSettingsViewController = GeneralSettingsViewController()
            navigationController?.pushViewController(generalSettingsViewController, animated: true)
        }
    }

    // Pushes to the headphone controls if shown from the what's new
    private func showHeadphoneControlsFromWhatsNew() {
        guard AnnouncementFlow.current == .bookmarksProfile else { return }

        let controller = HeadphoneSettingsViewController()
        navigationController?.pushViewController(controller, animated: true)
        AnnouncementFlow.current = .none
    }

    // MARK: - Referrals
    @objc func refreshReferrals() {
        updateDisplayedData()
    }

    private lazy var referralsButton: UIBarButtonItem = {
        let button = UIBarButtonItem(image: UIImage(named: ReferralsConstants.giftIcon), style: .plain, target: self, action: #selector(referralsTapped))
        return button
    }()

    @objc private func referralsTapped() {
        guard let referralsOfferInfo = ReferralsCoordinator.shared.referralsOfferInfo else {
            return
        }
        let viewModel = ReferralSendPassModel(offerInfo: referralsOfferInfo,
                                              onShareGuestPassTap: { [weak self] in
            self?.dismiss(animated: true)
        }, onCloseTap: { [weak self] in
            self?.dismiss(animated: true)
        })
        let vc = ReferralSendPassVC(viewModel: viewModel)
        present(vc, animated: true)
    }

    private enum ReferralsConstants {
        static let giftIcon = "gift"
    }
}

// MARK: - PlusLockedInfoDelegate

extension ProfileViewController: PlusLockedInfoDelegate {
    func closeInfoTapped() {
        Settings.plusInfoDismissedOnProfile = true
        plusInfoView.isHidden = true
        updateFooterFrame()
    }

    var displayingViewController: UIViewController {
        self
    }

    var displaySource: PlusUpgradeViewSource {
        .profile
    }
}

// MARK: - What's New

private extension ProfileViewController {
    /// Keeps the dot on the What's New button in step with the feed, and the dot on the tab off, while
    /// Profile is on screen.
    func observeWhatsNewFeed() {
        guard FeatureFlag.whatsNewFeed.enabled else { return }

        let manager = WhatsNewManager.shared
        Publishers.Merge3(
            manager.$catalog.dropFirst().map { _ in },
            manager.$readState.dropFirst().map { _ in },
            NotificationCenter.default.publisher(for: ServerNotifications.showWhatsNewDotChanged).map { _ in }
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in
            self?.updateWhatsNewButton()
            self?.markWhatsNewFeedAsSeenIfOnScreen()
        }
        .store(in: &cancellables)
    }

    func markWhatsNewFeedAsSeenIfOnScreen() {
        guard FeatureFlag.whatsNewFeed.enabled, view.window != nil else { return }
        WhatsNewManager.shared.markFeedAsSeen()
    }

    func updateWhatsNewButton() {
        guard FeatureFlag.whatsNewFeed.enabled else { return }

        let showsDot = WhatsNewManager.shared.showsDotOnWhatsNewButton()
        let tintColor: UIColor? = LiquidGlass.isEnabled ? .label : nil
        let inbox = UIImage(named: "whatsnew_inbox")
        if showsDot {
            // The dot image bakes the colour in, so resolve `.label` against the active theme rather than
            // the system appearance: the window's interface style follows the theme, and may not have
            // changed yet when a theme change lands here.
            let traits = UITraitCollection(userInterfaceStyle: Theme.isDarkTheme ? .dark : .light)
            let iconColor = (tintColor ?? AppTheme.navBarIconsColor()).resolvedColor(with: traits)
            whatsNewButton.image = inbox?.withUnreadDot(color: ThemeColor.support05(), iconColor: iconColor)
        } else {
            whatsNewButton.image = inbox
        }
        whatsNewButton.tintColor = tintColor
        whatsNewButton.accessibilityValue = showsDot ? L10n.badgeNew : nil
    }
}

private extension UIImage {
    /// Draws the template image in `iconColor` with a dot of `color` over its top-right corner, as a
    /// fixed-colour image, since the inbox has no `.badge` symbol variant the way the bell did.
    func withUnreadDot(color: UIColor, iconColor: UIColor, diameter: CGFloat = 8) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            withTintColor(iconColor).draw(in: CGRect(origin: .zero, size: size))
            color.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: size.width - diameter, y: 0, width: diameter, height: diameter))
        }.withRenderingMode(.alwaysOriginal)
    }
}

// MARK: - Refresh Control

extension ProfileViewController {
    private func setupRefreshControl() {
        let controller = FullSyncRefreshController(source: .profile)
        refreshController = controller
        profileTable.refreshControl = controller.refreshControl
    }
}
