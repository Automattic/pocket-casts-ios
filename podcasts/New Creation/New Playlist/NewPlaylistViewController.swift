import UIKit
import SwiftUI
import PocketCastsDataModel

protocol FilterCreatedDelegate: AnyObject {
    func filterCreated(newFilter: EpisodeFilter)
    var presentingPlaylistDetail: Bool { get set }
}

class NewPlaylistViewController: PCViewController {
    enum CreationType: Equatable {
        case `default`
        case addEpisode(episode: Episode)
        case addEpisodes(episodes: [Episode])

        static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case (.default, .default):
                return true
            case (.addEpisode(let lhsEpisode), .addEpisode(let rhsEpisode)):
                return lhsEpisode.uuid == rhsEpisode.uuid
            case (.addEpisodes(let lhsEpisodes), .addEpisodes(let rhsEpisodes)):
                return lhsEpisodes.map(\.uuid) == rhsEpisodes.map(\.uuid)
            default:
                return false
            }
        }
    }

    private static let maximumContentSizeCategory: UIContentSizeCategory = .accessibilityExtraLarge

    private let creationType: CreationType
    private let analyticsSource: String?

    private var creationView: UIView?
    private var smartPlaylistsTip: UIViewController? = nil

    weak var delegate: FilterCreatedDelegate?

    private var playlistName: String = ""
    private var playlistNameTextField: ThemeableTextField! {
        didSet {
            playlistNameTextField.translatesAutoresizingMaskIntoConstraints = false
            playlistNameTextField.placeholder = L10n.playlistsDefaultNewPlaylist
            playlistNameTextField.text = L10n.playlistsDefaultNewPlaylist
            playlistNameTextField.placeholderStyle = .primaryText01
            playlistNameTextField.delegate = self
            playlistNameTextField.addTarget(self, action: #selector(textFieldDidChange), for: UIControl.Event.editingChanged)
            playlistNameTextField.clearsOnBeginEditing = false
            playlistNameTextField.clearButtonMode = .whileEditing
            playlistNameTextField.layoutMargins = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 8)
            playlistNameTextField.font = .font(ofSize: 15, weight: .medium, scalingWith: .subheadline, maxSizeCategory: Self.maximumContentSizeCategory)
            playlistNameTextField.adjustsFontForContentSizeCategory = true
            playlistNameTextField.tintColor = AppTheme.colorForStyle(.primaryField03)

            if let clearButton = playlistNameTextField.value(forKey: "clearButton") as? UIButton,
               let image = clearButton.image(for: .normal) {
                let tintedImage = image.withRenderingMode(.alwaysTemplate)
                clearButton.setImage(tintedImage, for: .normal)
                clearButton.tintColor = AppTheme.colorForStyle(.primaryField03)
            }
        }
    }

    private var textFieldBorderView: UIView! {
        didSet {
            textFieldBorderView.translatesAutoresizingMaskIntoConstraints = false
            textFieldBorderView.layer.borderWidth = 2
            textFieldBorderView.layer.cornerRadius = 6
            textFieldBorderView.layer.borderColor = AppTheme.colorForStyle(.primaryField03).cgColor
        }
    }

    private var saveButton: UIButton! {
        didSet {
            saveButton.translatesAutoresizingMaskIntoConstraints = false
            saveButton.backgroundColor = AppTheme.colorForStyle(.primaryInteractive01)
            saveButton.setTitle(L10n.playlistCreationCreatePlaylistButton, for: .normal)
            saveButton.tintColor = ThemeColor.primaryInteractive02()
            saveButton.titleLabel?.font = .font(ofSize: 18.0, weight: .semibold, scalingWith: .headline, maxSizeCategory: Self.maximumContentSizeCategory)
            saveButton.layer.cornerRadius = 12
            saveButton.titleLabel?.adjustsFontForContentSizeCategory = true
            saveButton.titleLabel?.numberOfLines = 0
            saveButton.titleLabel?.textAlignment = .center
            saveButton.addTarget(self, action: #selector(createManualPlaylist), for: .touchUpInside)
        }
    }

    init(creationType: CreationType = .default, analyticsSource: String? = nil) {
        self.creationType = creationType
        self.analyticsSource = analyticsSource
        super.init(nibName: nil, bundle: nil)
    }

    @MainActor required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.maximumContentSizeCategory = Self.maximumContentSizeCategory
        setupNavBar()
        if creationType == .default {
            navigationController?.navigationBar.maximumContentSizeCategory = Self.maximumContentSizeCategory
            addCloseButton()
        }
        setupContent()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        Analytics.track(.filterCreateShown)

        showSmartPlaylistTooltip()

        playlistNameTextField.becomeFirstResponder()
        playlistNameTextField.selectAll(nil)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        if isMovingFromParent {
            Analytics.track(.filterCreateCancelled)
        }
    }

    private func setupNavBar() {
        let backgroundColor = AppTheme.viewBackgroundColor
        changeNavTint(titleColor: AppTheme.colorForStyle(.primaryText01), iconsColor: AppTheme.colorForStyle(.primaryIcon03), backgroundColor: backgroundColor)

        title = L10n.playlistsDefaultNewPlaylist

        largeTitleFont = UIFont.font(ofSize: 22, weight: .bold, scalingWith: .title2, maxSizeCategory: Self.maximumContentSizeCategory)

        navigationController?.navigationBar.prefersLargeTitles = true
        navigationItem.largeTitleDisplayMode = .always

        if !LiquidGlass.isEnabled {
            configureLegacyOpaqueNavBarAppearance()
        }
    }

    private func configureLegacyOpaqueNavBarAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.backgroundColor = AppTheme.viewBackgroundColor
        appearance.largeTitleTextAttributes = [
            NSAttributedString.Key.foregroundColor: AppTheme.colorForStyle(.primaryText01)
        ]
        appearance.titleTextAttributes = [
            NSAttributedString.Key.foregroundColor: AppTheme.colorForStyle(.primaryText01)
        ]
        navigationController?.navigationBar.scrollEdgeAppearance = appearance
        navigationController?.navigationBar.standardAppearance = appearance
    }

    override func handleThemeChanged() {
        view.backgroundColor = AppTheme.viewBackgroundColor
        setupNavBar()
    }

    private func setupContent() {
        isModalInPresentation = true

        view.backgroundColor = AppTheme.viewBackgroundColor

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .interactive
        view.addSubview(scrollView)

        textFieldBorderView = ThemeableSelectionView()
        scrollView.addSubview(textFieldBorderView)

        playlistNameTextField = ThemeableTextField()
        scrollView.addSubview(playlistNameTextField)

        saveButton = UIButton(type: .custom)
        scrollView.addSubview(saveButton)

        var constraints = [
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            textFieldBorderView.topAnchor.constraint(equalTo: playlistNameTextField.topAnchor, constant: -8.0),
            textFieldBorderView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16.0),
            textFieldBorderView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16.0),
            textFieldBorderView.bottomAnchor.constraint(equalTo: playlistNameTextField.bottomAnchor, constant: 8),
            textFieldBorderView.heightAnchor.constraint(greaterThanOrEqualToConstant: 56),

            playlistNameTextField.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            playlistNameTextField.leadingAnchor.constraint(equalTo: textFieldBorderView.leadingAnchor, constant: 16.0),
            playlistNameTextField.trailingAnchor.constraint(equalTo: textFieldBorderView.trailingAnchor, constant: -16.0),

            saveButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            saveButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            saveButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 56),
            saveButton.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16)
        ]

        if creationType == .default {
            let creationViewUI = SmartPlaylistCreationView() { [weak self] in
                self?.createSmartPlaylist()
            }
            let themedVC = ThemedHostingController(rootView: creationViewUI)
            themedVC.sizingOptions = [.intrinsicContentSize, .preferredContentSize]
            self.addChild(themedVC)
            let creationView = themedVC.view!
            creationView.translatesAutoresizingMaskIntoConstraints = false
            scrollView.insertSubview(creationView, belowSubview: saveButton)
            themedVC.didMove(toParent: self)
            self.creationView = creationView

            constraints.append(contentsOf: [
                creationView.topAnchor.constraint(equalTo: playlistNameTextField.bottomAnchor, constant: 16.0),
                creationView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16.0),
                creationView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16.0),
                creationView.heightAnchor.constraint(greaterThanOrEqualToConstant: 59.0),
                saveButton.topAnchor.constraint(equalTo: creationView.bottomAnchor, constant: 24)
            ])
        } else {
            constraints.append(contentsOf: [
                saveButton.topAnchor.constraint(equalTo: playlistNameTextField.bottomAnchor, constant: 24)
            ])
        }

        NSLayoutConstraint.activate(constraints)
    }

    private func addCloseButton() {
        let closeButton = createStandardCloseButton(imageName: "cancel")
        closeButton.target = self
        closeButton.action = #selector(closeTapped)
        navigationItem.leftBarButtonItem = closeButton
    }

    @objc private func createManualPlaylist() {
        delegate?.presentingPlaylistDetail = true

        DataManager.shared.bumpSortPositionForAllPlaylists()

        let playlistName = self.playlistName.isEmpty ? L10n.playlistsDefaultNewPlaylist : self.playlistName
        let playlist = PlaylistManager.createNewPlaylist()
        let firstSortPosition = max(0, DataManager.shared.firstSortPositionForPlaylist() - 1)
        playlist.sortPosition = Int32(firstSortPosition)
        playlist.setTitle(playlistName, defaultTitle: L10n.playlistsDefaultNewPlaylist.localizedCapitalized)
        playlist.manual = true
        playlist.syncStatus = SyncStatus.notSynced.rawValue
        playlist.isNew = false
        playlist.sortType = PlaylistSort.dragAndDrop.rawValue
        DataManager.shared.save(playlist: playlist)
        if creationType == .default {
            UserDefaults.standard.set(playlist.uuid, forKey: Constants.UserDefaults.lastFilterShown)
            delegate?.filterCreated(newFilter: playlist)
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.playlistChanged, object: playlist)
        } else if case let .addEpisode(episode) = creationType {
            let didAdd = DataManager.shared.add(episodes: [episode], to: playlist)
            guard didAdd else {
                let theme: any ToastTheme = ToastIconTheme(iconName: "option-alert", iconColor: Theme.shared.primaryIcon01)
                Toast.show(L10n.playlistManualCreateErrorMessage, theme: theme)
                return
            }

            Analytics.track(.addToPlaylistsCreateNewPlaylistTapped, properties: ["source": analyticsSource ?? "unknown"])

            NotificationCenter.postOnMainThread(notification: Constants.Notifications.playlistChanged, object: playlist)

            Analytics.track(.filterCreated)
            Analytics.track(.filterCreateAsManualPlaylistTapped)

            if Settings.firstTimePlaylistCreated {
                Settings.shouldShowDragAndDropTip = true
            }

            // Dismiss all presented view controllers and show snackbar with navigation action
            if let rootVC = SceneHelper.rootViewController(includeTopMost: false) {
                rootVC.dismiss(animated: true) {
                    Toast.show(L10n.playlistEpisodesAddedToSinglePlaylist(playlist.playlistName), actions: [
                        .init(title: L10n.bookmarkAddedButtonTitle) {
                            NavigationManager.shared.navigateTo(
                                NavigationManager.filterPageKey,
                                data: [
                                    NavigationManager.filterUuidKey: playlist.uuid
                                ]
                            )
                        }
                    ])
                }
            }
            return
        } else if case let .addEpisodes(episodes) = creationType {
            let maxPlaylistItems = Constants.Limits.maxFilterItems
            if episodes.count > maxPlaylistItems {
                Toast.show(L10n.playlistManualAddTooManyEpisodesToast(maxPlaylistItems.localized(.decimal)))
                return
            }
            let didAdd = DataManager.shared.add(episodes: episodes, to: playlist)
            guard didAdd else {
                let theme: any ToastTheme = ToastIconTheme(iconName: "option-alert", iconColor: Theme.shared.primaryIcon01)
                Toast.show(L10n.playlistManualCreateErrorMessage, theme: theme)
                return
            }

            Analytics.track(.addToPlaylistsCreateNewPlaylistTapped, properties: ["source": analyticsSource ?? "unknown"])

            NotificationCenter.postOnMainThread(notification: Constants.Notifications.playlistChanged, object: playlist)

            Analytics.track(.filterCreated)
            Analytics.track(.filterCreateAsManualPlaylistTapped)

            if Settings.firstTimePlaylistCreated {
                Settings.shouldShowDragAndDropTip = true
            }

            // Dismiss all presented view controllers and show snackbar with navigation action
            if let rootVC = SceneHelper.rootViewController(includeTopMost: false) {
                rootVC.dismiss(animated: true) {
                    Toast.show(L10n.playlistEpisodesAddedToSinglePlaylist(playlist.playlistName), actions: [
                        .init(title: L10n.bookmarkAddedButtonTitle) {
                            NavigationManager.shared.navigateTo(
                                NavigationManager.filterPageKey,
                                data: [
                                    NavigationManager.filterUuidKey: playlist.uuid
                                ]
                            )
                        }
                    ])
                }
            }
            return
        }

        Analytics.track(.filterCreated)
        Analytics.track(.filterCreateAsManualPlaylistTapped)

        if Settings.firstTimePlaylistCreated {
            Settings.shouldShowDragAndDropTip = true
        }

        dismiss(animated: true, completion: nil)
    }

    private func createSmartPlaylist() {
        Analytics.track(.filterCreateAsSmartPlaylistTapped)

        view.endEditing(true)

        let playlistName = self.playlistName.isEmpty ? L10n.playlistsDefaultNewPlaylist : self.playlistName
        let createPlaylistVC = PlaylistPreviewViewController(playlistName: playlistName)
        createPlaylistVC.delegate = delegate
        let navVC = SJUIUtils.navController(for: createPlaylistVC)
        present(navVC, animated: true, completion: nil)
    }

    @objc private func closeTapped(_ sender: Any) {
        Analytics.track(.filterCreateCancelled)
        delegate?.presentingPlaylistDetail = false
        dismiss(animated: true, completion: nil)
    }

    @objc private func textFieldDidChange() {
        playlistName = playlistNameTextField.text ?? ""
    }

    private func showSmartPlaylistTooltip() {
        if creationType != .default || !Settings.shouldShowNewFilterTipInCreationView {
            return
        }

        guard
            let source = creationView,
            let vc = tip(
                title: L10n.smartPlaylistsTipViewCreationTitle,
                message: L10n.smartPlaylistsTipViewCreationDescription,
                sourceView: source,
                sourceRect: source.bounds
            )
        else {
            return
        }
        smartPlaylistsTip = vc

        present(vc, animated: true) {
            Settings.shouldShowNewFilterTipInCreationView = false
        }
    }

    private func dismissTipView() {
        smartPlaylistsTip?.dismiss(animated: true) { [weak self] in
            self?.smartPlaylistsTip = nil
        }
    }

    private func tip(
        width: CGFloat = 290,
        title: String,
        message: String,
        sourceView: UIView?,
        sourceRect: CGRect
    ) -> UIViewController? {
        let vc = SmartPlaylistTipViewController(title: title, message: message, width: width) { [weak self] in
            self?.dismissTipView()
        }
        vc.modalPresentationStyle = .popover
        guard let popoverPresentationController = vc.popoverPresentationController else {
            return nil
        }
        popoverPresentationController.delegate = self
        popoverPresentationController.permittedArrowDirections = [.up]
        popoverPresentationController.sourceView = sourceView
        popoverPresentationController.sourceRect = sourceRect
        if !LiquidGlass.isEnabled {
            popoverPresentationController.backgroundColor = ThemeColor.primaryUi01()
        }
        return vc
    }
}

extension NewPlaylistViewController: UITextFieldDelegate {
    func textFieldShouldClear(_ textField: UITextField) -> Bool {
        playlistName = ""
        return true
    }
}

extension NewPlaylistViewController: UIPopoverPresentationControllerDelegate {
    func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle {
        // Return no adaptive presentation style, use default presentation behaviour
        return .none
    }

    func popoverPresentationControllerDidDismissPopover(_ popoverPresentationController: UIPopoverPresentationController) {
        dismissTipView()
    }
}

private final class SmartPlaylistTipViewController: UIViewController {
    private let tipTitle: String
    private let message: String
    private let width: CGFloat
    private let onTap: () -> Void

    init(title: String, message: String, width: CGFloat, onTap: @escaping () -> Void) {
        self.tipTitle = title
        self.message = message
        self.width = width
        self.onTap = onTap
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let titleLabel = UILabel()
        titleLabel.text = tipTitle
        titleLabel.font = .font(ofSize: 15, weight: .bold, scalingWith: .body)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = ThemeColor.primaryText01()
        titleLabel.numberOfLines = 2

        let messageLabel = UILabel()
        messageLabel.text = message
        messageLabel.font = .font(ofSize: 14, scalingWith: .body)
        messageLabel.adjustsFontForContentSizeCategory = true
        messageLabel.textColor = ThemeColor.primaryText02()
        messageLabel.numberOfLines = 4

        let stackView = UIStackView(arrangedSubviews: [titleLabel, messageLabel])
        stackView.axis = .vertical
        stackView.spacing = 10
        stackView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            stackView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stackView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stackView.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -16)
        ])

        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(didTap)))

        preferredContentSize = view.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
    }

    @objc private func didTap() {
        onTap()
    }
}
