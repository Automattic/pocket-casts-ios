import Foundation
import PocketCastsUtils
import UIKit

extension MainTabBarController {
    func setupKeyboardShortcuts() {
        #if !targetEnvironment(macCatalyst)
        // playback
        addKeyCommand(playPauseCommand)

        let skipBackCommand = UIKeyCommand(title: L10n.skipBack, action: #selector(handleSkipBack), input: UIKeyCommand.inputLeftArrow, modifierFlags: [.command])
        addKeyCommand(skipBackCommand)

        let skipForwardCommand = UIKeyCommand(title: L10n.skipForward, action: #selector(handleSkipForward), input: UIKeyCommand.inputRightArrow, modifierFlags: [.command])
        addKeyCommand(skipForwardCommand)

        let openPlayerCommand = UIKeyCommand(title: L10n.keycommandOpenPlayer, action: #selector(handleOpenPlayer), input: UIKeyCommand.inputUpArrow, modifierFlags: [.command])
        addKeyCommand(openPlayerCommand)

        let closePlayerCommand = UIKeyCommand(title: L10n.keycommandClosePlayer, action: #selector(handleClosePlayer), input: UIKeyCommand.inputDownArrow, modifierFlags: [.command])
        addKeyCommand(closePlayerCommand)

        let decreaseSpeedCommand = UIKeyCommand(title: L10n.keycommandDecreaseSpeed, action: #selector(handleDecreaseSpeed), input: "[", modifierFlags: [.command])
        addKeyCommand(decreaseSpeedCommand)

        let increaseSpeedCommand = UIKeyCommand(title: L10n.keycommandIncreaseSpeed, action: #selector(handleIncreaseSpeed), input: "]", modifierFlags: [.command])
        addKeyCommand(increaseSpeedCommand)

        // navigation
        let podcastsCommand = UIKeyCommand(title: L10n.podcastsPlural, action: #selector(handlePodcasts), input: "1", modifierFlags: [.command])
        addKeyCommand(podcastsCommand)

        let filtersCommand = UIKeyCommand(title: L10n.filters, action: #selector(handleFilters), input: "2", modifierFlags: [.command])
        addKeyCommand(filtersCommand)

        let discoverCommand = UIKeyCommand(title: L10n.discover, action: #selector(handleDiscover), input: "3", modifierFlags: [.command])
        addKeyCommand(discoverCommand)

        let upNextCommand = UIKeyCommand(title: L10n.upNext, action: #selector(handleUpNext), input: "4", modifierFlags: [.command])
        addKeyCommand(upNextCommand)

        let profileCommand = UIKeyCommand(title: L10n.profile, action: #selector(handleProfile), input: "5", modifierFlags: [.command])
        addKeyCommand(profileCommand)

        let searchCommand = UIKeyCommand(title: L10n.search, action: #selector(handleSearch), input: "f", modifierFlags: [.command])
        addKeyCommand(searchCommand)
        #endif
    }

    @objc func handleSearch() {
        #if targetEnvironment(macCatalyst)
        if #available(macCatalyst 18.0, *), macSidebarPrepareSearch() {
            DispatchQueue.main.async {
                NotificationCenter.postOnMainThread(notification: Constants.Notifications.searchRequested, object: nil)
            }
            return
        }
        #endif
        NotificationCenter.postOnMainThread(notification: Constants.Notifications.searchRequested, object: nil)
    }

    @objc func handlePlayPauseKey() {
        PlaybackManager.shared.playPause()
    }

    @objc private func handleSkipBack() {
        PlaybackManager.shared.skipBack()
    }

    @objc private func handleSkipForward() {
        PlaybackManager.shared.skipForward()
    }

    @objc private func handlePodcasts() {
        navigateToPodcastList(true)
    }

    @objc private func handleFilters() {
        navigateToFilterTab()
    }

    @objc private func handleDiscover() {
        navigateToDiscover(true)
    }

    @objc private func handleUpNext() {
        navigateToUpNext(true)
    }

    @objc private func handleProfile() {
        navigateToProfile(animated: true)
    }

    @objc private func handleDecreaseSpeed() {
        PlaybackManager.shared.decreasePlaybackSpeed()
    }

    @objc private func handleIncreaseSpeed() {
        PlaybackManager.shared.increasePlaybackSpeed()
    }

    @objc private func handleOpenPlayer() {
        NavigationManager.shared.miniPlayer?.openFullScreenPlayer()
    }

    @objc private func handleClosePlayer() {
        NavigationManager.shared.miniPlayer?.closeFullScreenPlayer()
    }

    @objc func textEditingDidStart() {
        #if !targetEnvironment(macCatalyst)
        removeKeyCommand(playPauseCommand)
        #endif
    }

    @objc func textEditingDidEnd() {
        #if !targetEnvironment(macCatalyst)
        addKeyCommand(playPauseCommand)
        #endif
    }
}

#if targetEnvironment(macCatalyst)
extension MainTabBarController {
    static func buildMacMenus(with builder: UIMenuBuilder) {
        builder.remove(menu: .format)
        builder.remove(menu: .document)

        let settingsCommand = UIKeyCommand(title: L10n.macMenuSettings, action: #selector(handleSettings), input: ",", modifierFlags: .command)
        builder.insertSibling(UIMenu(options: .displayInline, children: [settingsCommand]), afterMenu: .about)

        let searchCommand = UIKeyCommand(title: L10n.search, action: #selector(handleSearch), input: "f", modifierFlags: .command)
        builder.replaceChildren(ofMenu: .find) { _ in [searchCommand] }

        let tabCommands = [
            UIKeyCommand(title: L10n.podcastsPlural, action: #selector(handlePodcasts), input: "1", modifierFlags: .command),
            UIKeyCommand(title: L10n.playlists, action: #selector(handleFilters), input: "2", modifierFlags: .command),
            UIKeyCommand(title: L10n.discover, action: #selector(handleDiscover), input: "3", modifierFlags: .command),
            UIKeyCommand(title: L10n.upNext, action: #selector(handleUpNext), input: "4", modifierFlags: .command),
            UIKeyCommand(title: L10n.profile, action: #selector(handleProfile), input: "5", modifierFlags: .command)
        ]
        builder.insertChild(UIMenu(options: .displayInline, children: tabCommands), atStartOfMenu: .view)

        let controls = UIMenu(title: L10n.macMenuControls, identifier: .init("au.com.shiftyjelly.podcasts.controls"), children: [
            UIMenu(options: .displayInline, children: [
                UIKeyCommand(title: L10n.keycommandPlayPause, action: #selector(handlePlayPauseKey), input: " ", modifierFlags: [])
            ]),
            UIMenu(options: .displayInline, children: [
                UIKeyCommand(title: L10n.skipBack, action: #selector(handleSkipBack), input: UIKeyCommand.inputLeftArrow, modifierFlags: .command),
                UIKeyCommand(title: L10n.skipForward, action: #selector(handleSkipForward), input: UIKeyCommand.inputRightArrow, modifierFlags: .command)
            ]),
            UIMenu(options: .displayInline, children: [
                UIKeyCommand(title: L10n.keycommandIncreaseSpeed, action: #selector(handleIncreaseSpeed), input: "]", modifierFlags: .command),
                UIKeyCommand(title: L10n.keycommandDecreaseSpeed, action: #selector(handleDecreaseSpeed), input: "[", modifierFlags: .command)
            ]),
            UIMenu(options: .displayInline, children: [
                UIKeyCommand(title: L10n.keycommandOpenPlayer, action: #selector(handleOpenPlayer), input: UIKeyCommand.inputUpArrow, modifierFlags: .command),
                UIKeyCommand(title: L10n.keycommandClosePlayer, action: #selector(handleClosePlayer), input: UIKeyCommand.inputDownArrow, modifierFlags: .command)
            ])
        ])
        builder.insertSibling(controls, afterMenu: .view)
    }

    override func validate(_ command: UICommand) {
        super.validate(command)

        switch command.action {
        case #selector(handlePlayPauseKey):
            command.title = PlaybackManager.shared.isPlaying ? L10n.pause : L10n.play
            command.attributes = PlaybackManager.shared.currentEpisode == nil ? .disabled : []
        case #selector(handleSkipBack), #selector(handleSkipForward), #selector(handleIncreaseSpeed), #selector(handleDecreaseSpeed), #selector(handleOpenPlayer), #selector(handleClosePlayer):
            command.attributes = PlaybackManager.shared.currentEpisode == nil ? .disabled : []
        default:
            break
        }
    }

    @objc private func handleSettings() {
        showSettings(row: nil)
    }
}
#endif
