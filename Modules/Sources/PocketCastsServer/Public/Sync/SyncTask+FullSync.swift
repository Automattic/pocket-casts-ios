import Foundation
import PocketCastsDataModel
import PocketCastsUtils

extension SyncTask {
    func processServerPlaylists(_ playlists: [(EpisodeFilter, [Episode])]) {
        // before looking at the server playlists, mark any we have here locally as needing to be syncing so they get pushed up with the next sync
        DataManager.shared.markAllPlaylistsUnsynced()

        playlists.forEach { playlist, serverEpisodes in
            // if we have this playlist locally, assume the server version is more up to date, so blow ours away
            if let localPlaylist = DataManager.shared.findPlaylist(uuid: playlist.uuid) {
                DataManager.shared.delete(playlist: localPlaylist)
            }

            // save the server version of the filter, as long as it's not deleted
            guard !playlist.wasDeleted else {
                return
            }

            if FeatureFlag.skipEmptyPlaylistQueriesInFullSync.enabled, serverEpisodes.isEmpty {
                playlist.syncStatus = SyncStatus.synced.rawValue
                DataManager.shared.save(playlist: playlist)
                return
            }

            var addedEpisodes: [Episode] = []

            // Add missing episodes
            let matchedEpisodeUuids = Set(DataManager.shared.playlistEpisodes(for: playlist).map { $0.uuid })
            addedEpisodes = serverEpisodes.filter { !matchedEpisodeUuids.contains($0.uuid) }

            playlist.syncStatus = SyncStatus.synced.rawValue
            DataManager.shared.save(playlist: playlist)
            let didAdd = DataManager.shared.add(episodes: addedEpisodes, to: playlist)
            if !didAdd {
                let playlistCount = DataManager.shared.allPlaylistEpisodeCount(for: playlist, episodeUuidToAdd: nil, includingArchivedEpisodes: true)
                FileLog.shared.addMessage("SyncTask: Tried to add too many episodes from server playlist \(playlist.playlistName) episodeCount: \(addedEpisodes) playlistCount: \(playlistCount)")
            }
        }
    }

    func processServerHomeGrid(podcasts: [PodcastSyncInfo]?, folders: [FolderSyncInfo]?, lastSyncAt: String) {
        // before looking at the server podcasts, mark any we have here locally as needing to be syncing so they get pushed up with the next sync
        DataManager.shared.markAllPodcastsUnsyncedWhereLastSyncAtNot(lastSyncAt)

        // for folders we take the opposite approach, anything you currently have on device is old and should be replaced with the server copy
        DataManager.shared.clearAllFolderInformation()

        // import any folders first, since that's fast and needs no extra calls
        if let folders {
            for folder in folders {
                processFolder(folder)
            }
        }

        guard let podcasts else { return }

        totalToImport = podcasts.count
        NotificationCenter.default.post(name: ServerNotifications.syncProgressPodcastCount, object: totalToImport)

        upToPodcast = 0
        for podcast in podcasts {
            importQueue.addOperation {
                self.upToPodcast += 1
                NotificationCenter.default.post(name: ServerNotifications.syncProgressPodcastUpto, object: self.upToPodcast)

                self.processPodcast(podcast, lastSyncAt: lastSyncAt)
            }
        }
        importQueue.waitUntilAllOperationsAreFinished()

        NotificationCenter.default.post(name: ServerNotifications.syncProgressImportedPodcasts, object: nil)
    }

    private func processFolder(_ folder: FolderSyncInfo) {
        FolderHelper.addFolderToDatabase(folder)
    }

    func processPodcast(_ podcast: PodcastSyncInfo, lastSyncAt: String) {
        guard let uuid = podcast.uuid else { return }

        if let localPodcast = DataManager.shared.findPodcast(uuid: uuid), lastSyncAt == localPodcast.fullSyncLastSyncAt {
            FileLog.shared.addMessage("Skipping processing of podcast \(uuid) in full sync, already done previously")
            localPodcast.folderUuid = podcast.folderUuid
            DataManager.shared.save(podcast: localPodcast)
            return
        }

        FileLog.shared.addMessage("Processing podcast \(uuid)")
        let deadline = DispatchTime.now() + 30.seconds
        let dispatchGroup = DispatchGroup()
        dispatchGroup.enter()
        if FeatureFlag.fullSyncEpisodeStateInParallel.enabled {
            addPodcastWithEpisodeState(podcast, uuid: uuid, lastSyncAt: lastSyncAt) {
                dispatchGroup.leave()
            }
        } else {
            addPodcastThenRetrieveEpisodeState(podcast, uuid: uuid, lastSyncAt: lastSyncAt) {
                dispatchGroup.leave()
            }
        }

        _ = dispatchGroup.wait(timeout: deadline)
    }

    private func addPodcastThenRetrieveEpisodeState(_ podcast: PodcastSyncInfo, uuid: String, lastSyncAt: String, completion: @escaping () -> Void) {
        ServerPodcastManager.shared.addFromUuid(podcastUuid: uuid, subscribe: true, fromSync: true) { success in
            if !success {
                completion()

                return
            }

            guard let localPodcast = DataManager.shared.findPodcast(uuid: uuid) else { return }

            self.applySyncInfo(podcast, lastSyncAt: lastSyncAt, to: localPodcast)

            // now grab the sync info for the episodes
            let retrieveEpisodesTask = RetrieveEpisodesTask(podcastUuid: uuid)
            retrieveEpisodesTask.completion = { episodes in
                DataManager.shared.save(podcast: localPodcast)

                guard let episodes else { return }

                DataManager.shared.saveBulkEpisodeSyncInfo(episodes: DataConverter.convert(syncInfoEpisodes: episodes))
            }
            retrieveEpisodesTask.runTaskSynchronously()
            completion()
        }
    }

    private func addPodcastWithEpisodeState(_ podcast: PodcastSyncInfo, uuid: String, lastSyncAt: String, completion: @escaping () -> Void) {
        let loadedPodcast = FullSyncLoadedPodcast()
        let podcastLoaded = DispatchGroup()

        podcastLoaded.enter()
        CacheServerHandler.shared.loadPodcastInfo(podcastUuid: uuid) { podcastInfo, lastModified in
            loadedPodcast.podcastInfo = podcastInfo
            loadedPodcast.lastModified = lastModified
            podcastLoaded.leave()
        }

        let episodes = ApiServerHandler.shared.retrieveEpisodeTaskSynchronouusly(podcastUuid: uuid)

        podcastLoaded.notify(queue: .global()) {
            guard let podcastInfo = loadedPodcast.podcastInfo else {
                completion()
                return
            }

            ServerPodcastManager.shared.addFromJson(podcastUuid: uuid, lastModified: loadedPodcast.lastModified, podcastInfo: podcastInfo, subscribe: true, autoDownloads: 0, fromSync: true) { added in
                defer { completion() }

                guard added, let localPodcast = DataManager.shared.findPodcast(uuid: uuid) else { return }

                self.applySyncInfo(podcast, lastSyncAt: lastSyncAt, to: localPodcast)
                DataManager.shared.save(podcast: localPodcast)

                guard let episodes else {
                    FileLog.shared.addMessage("SyncTask: Couldn't retrieve the episode state for podcast \(uuid)")
                    return
                }

                DataManager.shared.saveBulkEpisodeSyncInfo(episodes: DataConverter.convert(syncInfoEpisodes: episodes))
            }
        }
    }

    private func applySyncInfo(_ podcast: PodcastSyncInfo, lastSyncAt: String, to localPodcast: Podcast) {
        // we have added the podcast locally so add the synced info for it
        if let startFrom = podcast.autoStartFrom {
            localPodcast.startFrom = Int32(startFrom)
        }
        if let skipLast = podcast.autoSkipLast {
            localPodcast.skipLast = Int32(skipLast)
        }
        localPodcast.syncStatus = SyncStatus.synced.rawValue
        localPodcast.fullSyncLastSyncAt = lastSyncAt

        if let addedDate = podcast.dateAdded {
            localPodcast.addedDate = addedDate
        }

        localPodcast.folderUuid = podcast.folderUuid

        if let sortOrder = podcast.sortPosition {
            localPodcast.sortOrder = sortOrder
        }

        if let settings = podcast.settings {
            processSettings(settings, to: localPodcast)
        }
    }
}

/// The podcast the full sync loads while the import thread requests its episode state
private final class FullSyncLoadedPodcast: @unchecked Sendable {
    var podcastInfo: [String: Any]?
    var lastModified: String?
}

// MARK: - Bookmarks

extension SyncTask {
    /// Fully imports the server bookmarks and replaces the existing data if there is any available
    func processServerBookmarks(_ bookmarks: [Api_BookmarkResponse]) {
        let semaphore = DispatchSemaphore(value: 0)

        Task {
            let bookmarkManager = dataManager.bookmarks

            // Set all the bookmarks as synced
            await bookmarkManager.markAllBookmarksAsSynced()

            for apiBookmark in bookmarks {
                let existingBookmark = bookmarkManager.bookmark(for: apiBookmark.bookmarkUuid, allowDeleted: true)

                if let existingBookmark {
                    await bookmarkManager.permanentlyDelete(bookmarks: [existingBookmark]).when(false) {
                        FileLog.shared.addMessage("SyncTask: Process Server Bookmarks - Could not delete existing bookmark: \(apiBookmark.bookmarkUuid)")
                    }
                }

                // Add the incoming bookmark to the database
                bookmarkManager.add(from: apiBookmark, existingBookmark: existingBookmark).when(.none) {
                    FileLog.shared.addMessage("SyncTask: Process Server Bookmarks - Could not add bookmark: \(String(describing: try? apiBookmark.jsonString()))")
                }
            }

            semaphore.signal()
        }

        semaphore.wait()
    }
}

private extension BookmarkDataManager {
    func add(from apiBookmark: Api_BookmarkResponse, existingBookmark: Bookmark?) -> String? {
        let takesServerPassage = apiBookmark.passageModifiedDate.map { $0 >= (existingBookmark?.passageModified ?? .distantPast) } ?? false
        let takesServerReferenceTime = apiBookmark.referenceTimeModifiedDate.map { $0 >= (existingBookmark?.referenceTimeModified ?? .distantPast) } ?? false

        return add(uuid: apiBookmark.bookmarkUuid,
                   episodeUuid: apiBookmark.episodeUuid,
                   podcastUuid: apiBookmark.podcastUuid == DataConstants.userEpisodeFakePodcastId ? nil : apiBookmark.podcastUuid,
                   title: apiBookmark.title,
                   time: .init(apiBookmark.time),
                   dateCreated: apiBookmark.createdAt.date,
                   passage: takesServerPassage ? apiBookmark.bookmarkPassage : existingBookmark?.passage,
                   passageLocation: takesServerPassage ? apiBookmark.bookmarkPassageLocation : existingBookmark?.passageLocation,
                   passageModified: takesServerPassage ? apiBookmark.passageModifiedDate : existingBookmark?.passageModified,
                   referenceTime: takesServerReferenceTime ? apiBookmark.bookmarkReferenceTime : existingBookmark?.referenceTime,
                   referenceTimeModified: takesServerReferenceTime ? apiBookmark.referenceTimeModifiedDate : existingBookmark?.referenceTimeModified,
                   syncStatus: .synced)
    }
}

// MARK: - Settings

private extension SyncTask {
    func processSettings(_ settings: PodcastSettings, to podcast: Podcast) {
        let oldSettings = podcast.settings
        podcast.settings.$customEffects = settings.$customEffects
        podcast.settings.$autoStartFrom = settings.$autoStartFrom
        podcast.settings.$autoSkipLast = settings.$autoSkipLast
        podcast.settings.$trimSilence = settings.$trimSilence
        podcast.settings.$playbackSpeed = settings.$playbackSpeed
        podcast.settings.$boostVolume = settings.$boostVolume
        podcast.settings.$notification = settings.$notification
        podcast.settings.$autoArchive = settings.$autoArchive
        podcast.settings.$autoArchivePlayed = settings.$autoArchivePlayed
        podcast.settings.$autoArchiveInactive = settings.$autoArchiveInactive
        podcast.settings.$autoArchiveEpisodeLimit = settings.$autoArchiveEpisodeLimit
        podcast.settings.$addToUpNext = settings.$addToUpNext
        podcast.settings.$addToUpNextPosition = settings.$addToUpNextPosition
        podcast.settings.$episodesSortOrder = settings.$episodesSortOrder
        podcast.settings.$episodeGrouping = settings.$episodeGrouping
        podcast.settings.$showArchived = settings.$showArchived
        oldSettings.printDiff(from: podcast.settings, withIdentifier: podcast.uuid)
    }
}
