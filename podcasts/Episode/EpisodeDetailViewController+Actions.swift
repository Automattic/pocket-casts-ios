import Foundation
import PocketCastsDataModel
import PocketCastsUtils
import UIKit

extension EpisodeDetailViewController {
    // MARK: - Button Actions

    @IBAction func addTapped(_ sender: UIButton) {
        let addPicker = OptionsPicker(title: nil, themeOverride: themeOverride)

        if !PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid) {
            let playNextAction = OptionAction(label: L10n.playNextInUpNext, icon: "list_playnext") { [weak self] in
                guard let self else { return }
                if PlaybackManager.shared.inUpNext(episode: self.episode) {
                    PlaybackManager.shared.queue.move(episode: self.episode, to: 0)
                    self.confirmUpNextChange(L10n.episodeDetailMovedToTopOfUpNext)
                } else {
                    PlaybackManager.shared.addToUpNext(episode: self.episode, ignoringQueueLimit: true, toTop: true, userInitiated: true)
                    self.confirmUpNextChange(L10n.episodeDetailAddedToUpNext)
                }
            }
            addPicker.addAction(action: playNextAction)

            let playLastAction = OptionAction(label: L10n.playLastInUpNext, icon: "list_playlast") { [weak self] in
                guard let self else { return }
                if PlaybackManager.shared.inUpNext(episode: self.episode) {
                    let queue = PlaybackManager.shared.queue
                    queue.move(episode: self.episode, to: queue.upNextCount() - 1)
                    self.confirmUpNextChange(L10n.episodeDetailMovedToBottomOfUpNext)
                } else {
                    PlaybackManager.shared.addToUpNext(episode: self.episode, ignoringQueueLimit: true, toTop: false, userInitiated: true)
                    self.confirmUpNextChange(L10n.episodeDetailAddedToUpNext)
                }
            }
            addPicker.addAction(action: playLastAction)
        }

        let addToPlaylistAction = OptionAction(label: L10n.playlistManualEpisodeAddToPlaylist, icon: "plus-circle") { [weak self] in
            guard let self else { return }
            let chooser = ManualPlaylistsChooserViewController(episode: self.episode, analyticsSource: "episode_details")
            let navVC = SJUIUtils.navController(for: chooser)
            self.present(navVC, animated: true, completion: nil)
        }
        addPicker.addAction(action: addToPlaylistAction)

        if isInUpNext {
            let removeFromUpNextAction = OptionAction(label: L10n.removeFromUpNext, icon: "episode-removenext") { [weak self] in
                guard let self else { return }
                let episode = self.episode
                let position = PlaybackManager.shared.queue.allEpisodeUuids().firstIndex { $0.uuid == episode.uuid }
                PlaybackManager.shared.removeIfPlayingOrQueued(episode: episode, fireNotification: true, userInitiated: true)

                let undoAction = position.map { position in
                    Toast.Action(title: L10n.undo) {
                        PlaybackManager.shared.queue.insert(episode: episode, position: position)
                    }
                }
                self.confirmUpNextChange(L10n.episodeDetailRemovedFromUpNext, actions: undoAction.map { [$0] })
            }
            addPicker.addAction(action: removeFromUpNextAction)
        }

        addPicker.present(from: self)
    }

    @IBAction func episodeStatusTapped(_ sender: Any) {
        AnalyticsEpisodeHelper.shared.currentSource = analyticsSource

        if episode.played() {
            EpisodeManager.markAsUnplayed(episode: episode, fireNotification: true)
        } else {
            EpisodeManager.markAsPlayed(episode: episode, fireNotification: true)
        }
    }

    @IBAction func archiveTapped(_ sender: Any) {
        if episode.archived {
            EpisodeManager.unarchiveEpisode(episode: episode, fireNotification: true)
        } else {
            EpisodeManager.archiveEpisode(episode: episode, fireNotification: true)
            dismiss(animated: true, completion: nil)
        }
    }

    @IBAction func playPauseTapped(_ sender: UIButton) {
        let isNowPlaying = PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid)
        if isNowPlaying {
            // dismiss the dialog if the user hit play
            if !PlaybackManager.shared.isPlaying {
                dismiss(animated: true, completion: nil)
            }
        } else {
            dismiss(animated: true, completion: nil)
        }
        playPauseEpisode(isPlaying: isNowPlaying)
    }

    func playPauseEpisode(isPlaying: Bool, from time: TimeInterval? = nil) {
        let timestamp = time ?? timestamp
        if isPlaying {
            if let timestamp {
                dataManager.saveEpisode(playedUpTo: timestamp, episode: episode, updateSyncFlag: false)
                PlaybackManager.shared.seekTo(time: timestamp, startPlaybackAfterSeek: false)
                updateProgress()
            }

            PlaybackActionHelper.playPause()
        } else {
            if let timestamp {
                episode.playingStatus = PlayingStatus.inProgress.rawValue
                episode.playedUpTo = timestamp
                dataManager.save(episode: episode)
                updateProgress()
            }
            PlaybackActionHelper.play(episode: episode, playlist: fromPlaylist)
        }
    }

    @IBAction func downloadTapped(_ sender: UIButton) {
        if episode.downloaded(pathFinder: DownloadManager.shared) {
            // The playing episode keeps its file so playback isn't interrupted
            guard !PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid) else {
                SJUIUtils.showAlert(title: L10n.playerEpisodeRemoveDownloadPlayingTitle, message: L10n.playerEpisodeRemoveDownloadPlayingMessage, from: self)
                return
            }

            let confirmation = OptionsPicker(title: L10n.podcastDetailsRemoveDownload)
            let yesAction = OptionAction(label: L10n.remove, icon: nil) {
                self.deleteDownloadedFile()
                self.updateColors()
            }
            yesAction.destructive = true
            confirmation.addAction(action: yesAction)

            confirmation.present(from: self)
        } else if episode.downloading() || episode.queued() || episode.waitingForWifi() {
            PlaybackActionHelper.stopDownload(episodeUuid: episode.uuid)
        } else {
            PlaybackActionHelper.download(episodeUuid: episode.uuid)
        }
    }

    // MARK: - UI State

    func updateButtonStates() {
        guard let updatedEpisode = dataManager.findEpisode(uuid: episode.uuid) else { return }
        episode = updatedEpisode

        let playbackManager = PlaybackManager.shared

        playPauseBtn.isPlaying = playbackManager.isActivelyPlaying(episodeUuid: episode.uuid)

        if episode.downloaded(pathFinder: DownloadManager.shared) {
            downloadBtn.setImage(UIImage(named: "episode-downloaded"), for: .normal)
            downloadBtn.setTitle(SizeFormatter.shared.noDecimalFormat(bytes: episode.sizeInBytes), for: .normal)
            downloadBtn.accessibilityLabel = L10n.removeDownload
        } else if episode.queued() || episode.downloading() || episode.waitingForWifi() {
            downloadBtn.setImage(UIImage(named: "episode-cancel"), for: .normal)
            downloadBtn.accessibilityLabel = L10n.cancelDownload
        } else {
            downloadBtn.setImage(UIImage(named: "episode-download"), for: .normal)
            let sizeAsStr = episode.sizeInBytes == 0 ? nil : SizeFormatter.shared.noDecimalFormat(bytes: episode.sizeInBytes)
            let downloadTitle: String
            if let sizeAsStr, !sizeAsStr.isEmpty {
                downloadTitle = sizeAsStr
            } else {
                downloadTitle = L10n.download
            }
            downloadBtn.setTitle(downloadTitle, for: .normal)
            downloadBtn.accessibilityLabel = L10n.download
        }

        if isInUpNext {
            addButton.setTitle(L10n.episodeDetailInUpNext, for: .normal)
            addButton.setImage(UIImage(named: "upnext"), for: .normal)
            addButton.accessibilityLabel = L10n.episodeDetailInUpNext
        } else {
            addButton.setTitle(L10n.episodeDetailAdd, for: .normal)
            addButton.setImage(UIImage(named: "episode-add"), for: .normal)
            addButton.accessibilityLabel = L10n.episodeDetailAdd
        }

        if episode.archived {
            archiveButton.setImage(UIImage(named: "episode-unarchive"), for: .normal)
            archiveButton.setTitle(L10n.unarchive, for: .normal)
        } else {
            archiveButton.setImage(UIImage(named: "episode-archive"), for: .normal)
            archiveButton.setTitle(L10n.archive, for: .normal)
        }

        if episode.played() {
            playStatusButton.setImage(UIImage(named: "episode-markunplayed"), for: .normal)
            playStatusButton.setTitle(L10n.markUnplayedShort, for: .normal)
        } else {
            playStatusButton.setImage(UIImage(named: "episode-markasplayed"), for: .normal)
            playStatusButton.setTitle(L10n.markPlayedShort, for: .normal)
        }
    }

    func updateProgress() {
        var progress: CGFloat = 0
        if PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid) {
            let currentTime = PlaybackManager.shared.currentTime
            let duration = PlaybackManager.shared.duration
            if currentTime > 0, duration > 0 {
                progress = min(1, CGFloat(currentTime / duration))
            }
        } else if let timestamp {
            progress = min(1, CGFloat(timestamp / episode.duration))
        }
        else if episode.played() {
            progress = 1
        } else if episode.playedUpTo > 0, episode.duration > 0 {
            progress = min(1, CGFloat(episode.playedUpTo / episode.duration))
        }

        if progressWidthConstraint.multiplier != progress {
            UIView.animate(withDuration: Constants.Animation.defaultAnimationTime, animations: {
                self.progressWidthConstraint = self.progressWidthConstraint.cloneWithMultipler(progress)
            })
        }
    }

    func updateMessageView() {
        if episode.playbackError() {
            setMessage(title: L10n.playbackFailed, details: episode.playbackErrorDetails ?? L10n.podcastDetailsPlaybackError, imageName: "option-alert")
        } else if episode.downloadFailed() {
            setMessage(title: L10n.downloadFailed, details: episode.downloadErrorDetails ?? L10n.podcastDetailsDownloadError, imageName: "option-alert")
        } else if episode.waitingForWifi() {
            setMessage(title: L10n.waitForWifi, details: L10n.podcastDetailsDownloadWifiQueue, imageName: "waiting-wifi")
        } else if !episode.archived, episode.excludeFromEpisodeLimit, podcast.autoArchiveEpisodeLimit > 0 {
            setMessage(title: L10n.podcastDetailsManualUnarchiveTitle,
                       details: L10n.podcastDetailsManualUnarchiveMsg(podcast.autoArchiveEpisodeLimit.localized()),
                       imageName: "episode-archive")
        } else {
            messageContainerView.isHidden = true
        }
    }

    private func setMessage(title: String, details: String, imageName: String) {
        messageTitle.text = title
        messageDetails.text = details
        messageIcon.image = UIImage(named: imageName)

        messageContainerView.isHidden = false
    }

    // MARK: - Helpers

    private var isInUpNext: Bool {
        PlaybackManager.shared.inUpNext(episode: episode) || PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid)
    }

    private func confirmUpNextChange(_ message: String, actions: [Toast.Action]? = nil) {
        HapticsHelper.triggerUpNextChangedHaptic()
        Toast.show(message, actions: actions)
    }

    private func deleteDownloadedFile() {
        // Keep the file of the playing episode so playback isn't interrupted
        guard !PlaybackManager.shared.isCurrentEpisode(uuid: episode.uuid) else { return }

        EpisodeManager.analyticsHelper.currentSource = analyticsSource

        EpisodeManager.deleteDownloadedFiles(episode: episode, userInitated: true)

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.episodeDownloadStatusChanged, object: episode.uuid)
    }
}
