#if targetEnvironment(macCatalyst)
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import UIKit

@available(macCatalyst 18.0, *)
extension MainTabBarController {
    private enum SidebarID {
        static let library = "sidebar.library"
        static let downloads = "sidebar.library.downloads"
        static let files = "sidebar.library.files"
        static let starred = "sidebar.library.starred"
        static let bookmarks = "sidebar.library.bookmarks"
        static let history = "sidebar.library.history"
        static let playlists = "sidebar.playlists"
        static let playlistPrefix = "sidebar.playlist."

        static func root(_ tab: Tab) -> String {
            "sidebar.root.\(tab)"
        }
    }

    func setUpMacSidebar(rootControllers: [Tab: UIViewController]) {
        func rootTab(_ tab: Tab, imageName: String) -> UITab {
            let controller = rootControllers[tab] ?? UIViewController()
            let uiTab = UITab(title: controller.tabBarItem.title ?? "", image: Self.sidebarImage(imageName), identifier: SidebarID.root(tab)) { _ in
                controller
            }
            uiTab.userInfo = imageName
            return uiTab
        }

        func childTab(_ identifier: String, title: String, imageName: String) -> UITab {
            let uiTab = UITab(title: title, image: Self.sidebarImage(imageName), identifier: identifier, viewControllerProvider: nil)
            uiTab.userInfo = imageName
            return uiTab
        }

        let library = UITabGroup(title: L10n.macSidebarLibrary, image: nil, identifier: SidebarID.library, children: [
            childTab(SidebarID.downloads, title: L10n.downloads, imageName: "profile-download"),
            childTab(SidebarID.files, title: L10n.files, imageName: "profile_files"),
            childTab(SidebarID.starred, title: L10n.statusStarred, imageName: "profile-star"),
            childTab(SidebarID.bookmarks, title: L10n.bookmarks, imageName: "bookmarks-profile"),
            childTab(SidebarID.history, title: L10n.listeningHistory, imageName: "profile-history")
        ]) { _ in
            SJUIUtils.navController(for: DownloadsViewController())
        }
        library.preferredPlacement = .sidebarOnly

        let playlistsController = rootControllers[.filter] ?? UIViewController()
        let allPlaylists = childTab(SidebarID.root(.filter), title: L10n.macSidebarAllPlaylists, imageName: "playlists_tab")
        let playlists = UITabGroup(title: L10n.playlists, image: nil, identifier: SidebarID.playlists, children: [allPlaylists] + playlistTabs()) { _ in
            playlistsController
        }
        playlists.preferredPlacement = .sidebarOnly

        let profile = rootTab(.profile, imageName: "profile_tab")
        profile.isHidden = true

        tabs = [
            rootTab(.podcasts, imageName: "podcasts_tab"),
            rootTab(.discover, imageName: "discover_tab"),
            rootTab(.upNext, imageName: "upnext_tab"),
            library,
            playlists,
            profile
        ]
        mode = .tabSidebar
        delegate = self
        sidebar.bottomBarView = MacSidebarAccountView { [weak self] in
            self?.selectRootTab(.profile)
        }

        for name in [Constants.Notifications.playlistChanged, ServerNotifications.syncCompleted] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.reloadMacSidebarPlaylists()
            }
        }
        NotificationCenter.default.addObserver(forName: Constants.Notifications.themeChanged, object: nil, queue: .main) { [weak self] _ in
            self?.updateMacSidebarAppearance()
        }
        overrideUserInterfaceStyle = Theme.shared.activeTheme.isDark ? .dark : .light
    }

    func macSidebarPrepareSearch() -> Bool {
        let searchableTabs = [Tab.podcasts, .discover].map(SidebarID.root)
        guard let identifier = selectedTab?.identifier, !searchableTabs.contains(identifier) else { return false }
        macSidebarSelect(.discover)
        return true
    }

    private static func sidebarImage(_ name: String) -> UIImage? {
        guard let image = UIImage(named: name) else { return nil }
        let side: CGFloat = 22
        let scale = min(side / image.size.width, side / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let origin = CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2)
        let tinted = image.withRenderingMode(.alwaysTemplate).withTintColor(ThemeColor.primaryIcon01())
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            tinted.draw(in: CGRect(origin: origin, size: size))
        }.withRenderingMode(.alwaysOriginal)
    }

    private func updateMacSidebarAppearance() {
        overrideUserInterfaceStyle = Theme.shared.activeTheme.isDark ? .dark : .light

        func update(_ tabs: [UITab]) {
            for tab in tabs {
                if let imageName = tab.userInfo as? String {
                    tab.image = Self.sidebarImage(imageName)
                }
                if let group = tab as? UITabGroup {
                    update(group.children)
                }
            }
        }
        update(tabs)
    }

    func macSidebarSelect(_ tab: Tab) {
        guard let uiTab = self.tab(forIdentifier: SidebarID.root(tab)) else { return }
        selectedTab = uiTab
        showMacSidebarContent(for: uiTab)
    }

    func macSidebarRootController(for tab: Tab) -> UIViewController? {
        guard let uiTab = self.tab(forIdentifier: SidebarID.root(tab)) else { return nil }
        return uiTab.parent?.viewController ?? uiTab.viewController
    }

    func macSidebarDidSelect(_ uiTab: UITab) {
        showMacSidebarContent(for: uiTab)

        guard let tab = pcTabs.first(where: { SidebarID.root($0) == uiTab.identifier }),
              let index = pcTabs.firstIndex(of: tab) else { return }
        trackTabOpened(tab)
        AnalyticsHelper.tabSelected(tab: tab)
        UserDefaults.standard.set(index, forKey: Constants.UserDefaults.lastTabOpened)
    }

    private func showMacSidebarContent(for uiTab: UITab) {
        guard let navigationController = uiTab.parent?.viewController as? UINavigationController else { return }

        let content: UIViewController
        switch uiTab.identifier {
        case SidebarID.downloads:
            content = DownloadsViewController()
        case SidebarID.files:
            content = UploadedViewController()
        case SidebarID.starred:
            content = StarredViewController()
        case SidebarID.bookmarks:
            content = BookmarksProfileListController()
        case SidebarID.history:
            content = ListeningHistoryViewController()
        case SidebarID.root(.filter):
            navigationController.popToRootViewController(animated: false)
            return
        default:
            guard uiTab.identifier.hasPrefix(SidebarID.playlistPrefix),
                  let playlist = DataManager.shared.findPlaylist(uuid: String(uiTab.identifier.dropFirst(SidebarID.playlistPrefix.count))),
                  let root = navigationController.viewControllers.first else { return }
            let detail = PlaylistDetailViewController(playlist: playlist, delegate: MacSidebarPlaylistDelegate.shared)
            detail.navigationItem.hidesBackButton = true
            navigationController.setViewControllers([root, detail], animated: false)
            return
        }
        navigationController.setViewControllers([content], animated: false)
    }

    private func reloadMacSidebarPlaylists() {
        guard let group = self.tab(forIdentifier: SidebarID.playlists) as? UITabGroup,
              let allPlaylists = group.children.first else { return }
        let existing = Dictionary(group.children.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        let children = [allPlaylists] + playlistTabs(reusing: existing)
        guard children.map(\.identifier) != group.children.map(\.identifier) else { return }
        group.children = children
    }

    private func playlistTabs(reusing existing: [String: UITab] = [:]) -> [UITab] {
        DataManager.shared.allPlaylists(includeDeleted: false).map { playlist in
            let identifier = SidebarID.playlistPrefix + playlist.uuid
            let imageName = playlist.iconImageName() ?? "filter_list"
            let uiTab = existing[identifier] ?? UITab(title: playlist.playlistName, image: nil, identifier: identifier, viewControllerProvider: nil)
            if uiTab.title != playlist.playlistName {
                uiTab.title = playlist.playlistName
            }
            if uiTab.userInfo as? String != imageName {
                uiTab.image = Self.sidebarImage(imageName)
                uiTab.userInfo = imageName
            }
            return uiTab
        }
    }
}

extension MainTabBarController: UITabBarControllerDelegate {
    @available(macCatalyst 18.0, *)
    func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
        macSidebarDidSelect(selectedTab)
    }
}

private final class MacSidebarPlaylistDelegate: FilterCreatedDelegate {
    static let shared = MacSidebarPlaylistDelegate()

    var presentingPlaylistDetail = false

    func filterCreated(newFilter: EpisodeFilter) {}
}

private final class MacSidebarAccountView: UIView {
    private let button = UIButton(type: .system)
    private let onTap: () -> Void

    init(onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)

        var configuration = UIButton.Configuration.plain()
        configuration.imagePadding = 10
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
        configuration.baseForegroundColor = .label
        button.configuration = configuration
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { [weak self] _ in self?.onTap() }, for: .primaryActionTriggered)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            button.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            button.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])

        update()
        for name in [ServerNotifications.syncCompleted, .userLoginDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.update()
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func update() {
        var configuration = button.configuration
        configuration?.image = UIImage(named: "profile_tab")?.withTintColor(.secondaryLabel, renderingMode: .alwaysOriginal)
        configuration?.title = ServerSettings.syncingEmail() ?? L10n.signIn
        button.configuration = configuration
    }
}

#endif
