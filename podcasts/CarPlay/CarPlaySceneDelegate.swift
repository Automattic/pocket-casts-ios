import CarPlay
import Combine
import Foundation
import PocketCastsDataModel
import PocketCastsServer
import UIKit
import PocketCastsUtils

class CarPlaySceneDelegate: CustomObserver, CPTemplateApplicationSceneDelegate, CPNowPlayingTemplateObserver {
    var interfaceController: CPInterfaceController?

    // Reloading
    var debouncer: Debounce = .init(delay: 0.2)

    private var isShowingBookmarkAdded = false
    private var bookmarkAddedResetWorkItem: DispatchWorkItem?

    weak var visibleTemplate: CPTemplate?

    private var startupObserver: AnyCancellable?

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        FileLog.shared.addMessage("CarPlay: didConnect")

        self.interfaceController = interfaceController
        interfaceController.delegate = self

        guard AppStartup.shared.isReady else {
            showStartupTemplate(in: interfaceController)
            AppStartup.shared.whenReady { [weak self, weak interfaceController] in
                guard let self, let interfaceController, interfaceController === self.interfaceController else { return }
                self.startupObserver = nil
                self.showTabs(in: interfaceController)
            }
            return
        }

        showTabs(in: interfaceController)
    }

    /// Shows what the app is doing until the startup sequence finishes, since the tabs need the database.
    private func showStartupTemplate(in interfaceController: CPInterfaceController) {
        let template = CPListTemplate(title: nil, sections: [])
        interfaceController.setRootTemplate(template, animated: false, completion: nil)

        startupObserver = AppStartup.shared.$state.sink { state in
            if case .failed = state {
                template.emptyViewTitleVariants = [L10n.appStartupFailedTitle]
            } else {
                template.emptyViewTitleVariants = [L10n.appStartupProgressTitle]
            }
        }
    }

    private func showTabs(in interfaceController: CPInterfaceController) {
        let tabTemplate = CPTabBarTemplate(templates: [createPodcastsTab(), createFiltersTab(), createDownloadsTab(), createMoreTab()])
        setupNowPlaying()

        interfaceController.setRootTemplate(tabTemplate, animated: true) { [weak interfaceController] _, error in
            if let error {
                FileLog.shared.addMessage("[CarPlay] Could not set the root template to \(tabTemplate.debugTitle). Error: \(error)")
                return
            }

            // Open on the playing episode, with the tabs behind it.
            if PlaybackManager.shared.isPlaying {
                interfaceController?.showNowPlaying()
            }
        }

        self.visibleTemplate = tabTemplate.selectedTemplate
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        FileLog.shared.addMessage("CarPlay: didDisconnect")
        removeAllCustomObservers()
        startupObserver = nil
        self.interfaceController?.delegate = nil
        self.interfaceController = nil

        CPNowPlayingTemplate.shared.remove(self)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // The traits are only set after the scene is active, and needed to size the images properly
        CarPlayImageHelper.carTraitCollection = interfaceController?.carTraitCollection
        self.visibleTemplate?.reloadData()

        appDelegate()?.handleBecomeActive()
        addChangeListeners()
    }

    private func addChangeListeners() {
        let notifications = [
            // Podcast Changes
            ServerNotifications.podcastsRefreshed,
            Constants.Notifications.opmlImportCompleted,

            // Filters
            Constants.Notifications.playlistChanged,

            // Episode changes
            Constants.Notifications.playbackPositionSaved,
            Constants.Notifications.episodeDownloaded,
            Constants.Notifications.episodePlayStatusChanged,
            Constants.Notifications.episodeArchiveStatusChanged,
            Constants.Notifications.episodeDurationChanged,
            Constants.Notifications.episodeDownloadStatusChanged,
            ServerNotifications.episodeTypeOrLengthChanged,
            Constants.Notifications.manyEpisodesChanged,

            // Up Next Changes
            Constants.Notifications.upNextQueueChanged,
            Constants.Notifications.upNextEpisodeAdded,
            Constants.Notifications.upNextEpisodeRemoved,

            // User Episodes
            Constants.Notifications.userEpisodeUpdated,
            Constants.Notifications.userEpisodeDeleted,
            ServerNotifications.userEpisodesRefreshed,

            // Artwork that was missing when the list was built
            NSNotification.Name.artworkDownloaded,
        ]

        for notification in notifications {
            addCustomObserver(notification, selector: #selector(handleDataUpdated))
        }

        let playbackNotifications = [
            Constants.Notifications.playbackTrackChanged,
            Constants.Notifications.playbackEnded,
            Constants.Notifications.podcastChaptersDidUpdate,
            Constants.Notifications.playbackStarted,
            Constants.Notifications.episodeStarredChanged,
            ServerNotifications.subscriptionStatusChanged,
            ServerNotifications.iapPurchaseCompleted
        ]

        for notification in playbackNotifications {
            addCustomObserver(notification, selector: #selector(handlePlaybackStateChanged))
        }
    }

    @objc private func handlePlaybackStateChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            let nowPlayingTemplate = CPNowPlayingTemplate.shared
            self.updateNowPlayingButtons(template: nowPlayingTemplate)

            // Also update the episode list if needed, this makes sure its updated when the episode ends
            self.handleDataUpdated()
        }
    }

    @objc private func handleDataUpdated() {
        DispatchQueue.main.async {
            // Prevent updating too often when multiple notifications fire at once
            self.debouncer.call {
                self.reloadVisibleTemplate()
            }
        }
    }

    func reloadVisibleTemplate() {
        visibleTemplate?.reloadData()
    }

    private func setupNowPlaying() {
        let nowPlayingTemplate = CPNowPlayingTemplate.shared
        nowPlayingTemplate.isUpNextButtonEnabled = true
        nowPlayingTemplate.isAlbumArtistButtonEnabled = true
        nowPlayingTemplate.add(self)

        updateNowPlayingButtons(template: nowPlayingTemplate)
    }

    private func updateNowPlayingButtons(template: CPNowPlayingTemplate) {
        var buttons = [CPNowPlayingButton]()

        if let image = UIImage(named: "car_markasplayed") {
            let markPlayedBtn = CPNowPlayingImageButton(image: image) { _ in
                guard let episode = PlaybackManager.shared.currentEpisode else { return }
                AnalyticsEpisodeHelper.shared.currentSource = .carPlay

                EpisodeManager.markAsPlayed(episode: episode, fireNotification: true)
            }
            buttons.append(markPlayedBtn)
        }

        let rateButton = CPNowPlayingPlaybackRateButton { [weak self] _ in
            self?.speedTapped()
        }

        buttons.append(rateButton)

        if let bookmarkButton = bookmarkButton() {
            buttons.append(bookmarkButton)
        }

        // show the chapter picker if there are chapters
        if PlaybackManager.shared.chapterCount() > 0, let chapterImage = UIImage(named: "car_chapters") {
            let chapterButton = CPNowPlayingImageButton(image: chapterImage) { [weak self] _ in
                self?.chaptersTapped()
            }

            buttons.append(chapterButton)
        }

        if let starButton = starButton() {
            buttons.append(starButton)
        }

        template.updateNowPlayingButtons(buttons)
    }

    private func starButton() -> CPNowPlayingImageButton? {
        let episode = PlaybackManager.shared.currentEpisode as? Episode

        let starImageName = episode?.keepEpisode == true ? "star_filled" : "star_empty"

        // Should never happen
        guard let image = UIImage(named: starImageName) else { return nil }

        let starButton = CPNowPlayingImageButton(image: image) { _ in
            guard let episode else { return }

            AnalyticsEpisodeHelper.shared.currentSource = .carPlay

            EpisodeManager.setStarred(!episode.keepEpisode, episode: episode, updateSyncStatus: SyncManager.isUserLoggedIn())
        }

        // This shouldn't happen, but disable the button if it does since the action won't do anything
        starButton.isEnabled = episode != nil

        return starButton
    }

    private func bookmarkButton() -> CPNowPlayingImageButton? {
        guard FeatureFlag.carPlayBookmarks.enabled, PaidFeature.bookmarks.isUnlocked else { return nil }

        let symbolName = isShowingBookmarkAdded ? "bookmark.fill" : "bookmark"
        let configuration = UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        guard let image = UIImage(systemName: symbolName, withConfiguration: configuration) else { return nil }

        let button = CPNowPlayingImageButton(image: image) { [weak self] _ in
            self?.bookmarkTapped()
        }
        button.isEnabled = PlaybackManager.shared.currentEpisode != nil

        return button
    }

    private func bookmarkTapped() {
        PlaybackManager.shared.bookmark(source: .carPlay)

        isShowingBookmarkAdded = true
        updateNowPlayingButtons(template: CPNowPlayingTemplate.shared)

        bookmarkAddedResetWorkItem?.cancel()
        let resetWorkItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.isShowingBookmarkAdded = false
            self.updateNowPlayingButtons(template: CPNowPlayingTemplate.shared)
        }
        bookmarkAddedResetWorkItem = resetWorkItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: resetWorkItem)
    }

    // MARK: - CPNowPlayingTemplateObserver

    func nowPlayingTemplateUpNextButtonTapped(_ nowPlayingTemplate: CPNowPlayingTemplate) {
        upNextTapped(showNowPlaying: false)
    }

    func nowPlayingTemplateAlbumArtistButtonTapped(_ nowPlayingTemplate: CPNowPlayingTemplate) {
        guard let playingEpisode = PlaybackManager.shared.currentEpisode else { return }

        if let episode = playingEpisode as? Episode, let podcast = episode.parentPodcast() {
            podcastTapped(podcast)
        } else if playingEpisode is UserEpisode {
            filesTapped()
        }
    }
}

// MARK: - CPInterfaceControllerDelegate
extension CarPlaySceneDelegate: CPInterfaceControllerDelegate {
    func templateDidAppear(_ template: CPTemplate, animated: Bool) {
        // We ignore the tab template because we only want to get the selected tab template
        // This will be called for both the tab template, and the selected tab
        guard (template as? CPTabBarTemplate) == nil, visibleTemplate != template else {
            return
        }

        visibleTemplate = template
        template.didAppear()
    }

    func templateDidDisappear(_ template: CPTemplate, animated: Bool) {
        template.didDisappear()
    }
}
