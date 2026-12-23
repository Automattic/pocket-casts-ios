import Foundation
import PocketCastsDataModel
import PocketCastsUtils
import CoreMedia

enum ChapterOrigin {
    case podcastIndex
    case nativeMedia
    case generated
    case showNotes
    case unknown

    var analyticsDescription: String {
        switch self {
        case .generated:
            "generated"
        case .nativeMedia:
            "native_media"
        case .showNotes:
            "show_notes"
        case .podcastIndex:
            "podcast_index"
        case .unknown:
            "unknown"
        }
    }
}

class ChapterManager: @unchecked Sendable {
    private var chapterParser = PodcastChapterParser()
    private var showInfoCoordinator: ShowInfoCoordinating
    private var chapters = [ChapterInfo]() {
        didSet {
            visibleChapters = chapters.filter { !$0.isHidden }
        }
    }
    private var visibleChapters = [ChapterInfo]()

    private var lastEpisodeUuid = ""

    var currentChapters = Chapters()

    var chaptersOrigin: ChapterOrigin = .unknown

    private var playableChapters: [ChapterInfo] {
        visibleChapters.filter { $0.isPlayable() }
    }

    init(
        chapterParser: PodcastChapterParser = PodcastChapterParser(),
        showInfoCoordinator: ShowInfoCoordinating = ShowInfoCoordinator.shared) {
        self.chapterParser = chapterParser
        self.showInfoCoordinator = showInfoCoordinator
    }

    func visibleChapterCount() -> Int {
        visibleChapters.count
    }

    func playableChapterCount() -> Int {
        playableChapters.count
    }

    func haveTriedToParseChaptersFor(episodeUuid: String?) -> Bool {
        lastEpisodeUuid == episodeUuid
    }

    func previousVisibleChapter() -> ChapterInfo? {
        guard let visibleChapter = currentChapters.visibleChapter else {
            return nil
        }
        let previousChapter: ChapterInfo?

        if let index = visibleChapters.firstIndex(of: visibleChapter) {
            previousChapter = visibleChapters.enumerated().filter { $0.offset < index && $0.element.isPlayable() }.map { $0.element }.last
        } else {
            previousChapter = nil
        }
        return previousChapter
    }

    func nextVisiblePlayableChapter() -> ChapterInfo? {
        guard let visibleChapter = currentChapters.visibleChapter else {
            return nil
        }
        let nextChapter: ChapterInfo?

        if let index = visibleChapters.firstIndex(of: visibleChapter) {
            nextChapter = visibleChapters.enumerated().first { $0.offset > index && $0.element.isPlayable() }.map { $0.element }
        } else {
            nextChapter = nil
        }
        return nextChapter
    }

    var lastChapter: ChapterInfo? {
        visibleChapters.last
    }

    func chapterAt(index: Int) -> ChapterInfo? {
        visibleChapters[safe: index]
    }

    func playableChapterAt(index: Int) -> ChapterInfo? {
        visibleChapters.filter({ $0.isPlayable() })[safe: index]
    }

    func index(for chapter: Chapters) -> Int? {
        guard let visibleChapter = chapter.visibleChapter else {
            return nil
        }

        return playableChapters.firstIndex(of: visibleChapter)
    }

    @discardableResult
    func updateCurrentChapter(time: TimeInterval) -> Bool {
        if chapters.isEmpty { return false }

        let chapters = chaptersForTime(time)
        let hasChanged = currentChapters != chapters

        if hasChanged {
            currentChapters = chapters
        }

        return hasChanged
    }

    func parseChapters(episode: BaseEpisode, duration: TimeInterval) {
        Task.detached { [weak self] in
            await self?.parseChapters(episode: episode, duration: duration)
        }
    }

    func parseChapters(episode: BaseEpisode, duration: TimeInterval) async {
        // store the last episode uuid we were asked to check chapters for, we use that below in case this method is called multiple times to not return old results
        nonisolated(unsafe) let episode = episode
        await MainActor.run {
            lastEpisodeUuid = episode.uuid
        }

        let (parsedChapters, origin) = await parseLocalAndRemoteChapters(for: episode, duration: duration)
        nonisolated(unsafe) let chapters = parsedChapters

        await MainActor.run {
            guard lastEpisodeUuid == episode.uuid else { return }

            if let origin {
                chaptersOrigin = origin
            }
            handleChaptersLoaded(chapters, for: episode)
        }
    }

    private func parseLocalAndRemoteChapters(for episode: BaseEpisode, duration: TimeInterval) async -> (chapters: [ChapterInfo], origin: ChapterOrigin?) {
        // Parse chapters from the file and request external chapters
        async let fileChaptersAsync = loadChapters(for: episode, duration: duration)

        async let (podloveChaptersAsync, podcastIndexChaptersAsync, generatedChaptersAsync) = await
        showInfoCoordinator.loadChapters(podcastUuid: episode.parentIdentifier(), episodeUuid: episode.uuid)

        do {
            let (fileChapters, podloveChapters, podcastIndexChapters, generatedChapters) = try await (fileChaptersAsync, podloveChaptersAsync, podcastIndexChaptersAsync, generatedChaptersAsync)

            // Prioritize embedded chapters, given for some shows it will take
            // into account dynamic ads
            if !fileChapters.isEmpty {
                FileLog.shared.addMessage("ChapterManager: using file chapters")
                return (fileChapters, .nativeMedia)
            }

            let (externalChapters, externalOrigin) = parseExternalChapters(podlove: podloveChapters, podcastIndex: podcastIndexChapters, generated: generatedChapters, duration: duration)
            if let externalChapters {
                FileLog.shared.addMessage("ChapterManager: using external chapters")
                return (externalChapters, externalOrigin)
            }

            FileLog.shared.addMessage("ChapterManager: failed. Displaying no chapters.")
            return ([], externalOrigin)
        } catch {
            let chapters = await fileChaptersAsync
            FileLog.shared.addMessage("ChapterManager: using file chapters because there was an error retrieving external sources")
            return (chapters, nil)
        }
    }

    private func loadChapters(for episode: BaseEpisode, duration: TimeInterval) async -> [ChapterInfo] {
        if episode.downloaded(pathFinder: DownloadManager.shared) {
            return await chapterParser.parseLocalFile(episode.pathToDownloadedFile(pathFinder: DownloadManager.shared), episodeDuration: duration)
        } else if let url = EpisodeManager.url(for: episode) {
            return await chapterParser.parseRemoteFile(url.absoluteString, episodeDuration: duration)
        }

        return []
    }

    private func parseExternalChapters(podlove: [Episode.Metadata.EpisodeChapter]?, podcastIndex: [PodcastIndexChapter]?, generated: [GeneratedChapter]?, duration: TimeInterval) -> (chapters: [ChapterInfo]?, origin: ChapterOrigin) {
        if let podcastIndex {
            return (chapterParser.parsePodcastIndexChapters(podcastIndex, episodeDuration: duration), .podcastIndex)
        }

        if let podlove {
            return (chapterParser.parsePodloveChapters(podlove, episodeDuration: duration), .showNotes)
        }

        if let generated {
            return (chapterParser.parseGeneratedChapters(generated, episodeDuration: duration), .generated)
        }

        return (nil, .unknown)
    }

    func clearChapterInfo() {
        lastEpisodeUuid = ""
        chapters.removeAll()
        currentChapters = Chapters()

        NotificationCenter.postOnMainThread(notification: Constants.Notifications.podcastChaptersDidUpdate)
    }

    func chaptersForTime(_ time: TimeInterval) -> Chapters {
        Chapters(chapters: chapters.filter { $0.startTime.seconds <= time && ($0.startTime.seconds + $0.duration) > time })
    }

    /// How much of the episode after `time` falls in deselected chapters, which playback skips.
    func deselectedDuration(after time: TimeInterval) -> TimeInterval {
        #if APPCLIP
        // The App Clip treats every chapter as unplayable, so it has nothing to subtract.
        return 0
        #else
        let ranges = visibleChapters
            .filter { !$0.isPlayable() }
            .map { (start: max(time, $0.startTime.seconds), end: $0.startTime.seconds + $0.duration) }
            .filter { $0.end > $0.start }
            .sorted { $0.start < $1.start }

        // Chapters can overlap, so count time shared by deselected chapters once.
        var total: TimeInterval = 0
        var coveredUntil = time
        for range in ranges where range.end > max(range.start, coveredUntil) {
            total += range.end - max(range.start, coveredUntil)
            coveredUntil = range.end
        }

        return total
        #endif
    }

    var chaptersAnalyticsProperties: [String: Any] {
        return ["origin": chaptersOrigin.analyticsDescription]
    }

    @MainActor
    private func handleChaptersLoaded(_ chapters: [ChapterInfo], for episode: BaseEpisode) {
        self.chapters = chapters

        episode.deselectedChapters?
            .split(separator: ",")
            .compactMap { Int($0) }
            .forEach { self.chapters[safe: $0]?.shouldPlay = false }

        updateCurrentChapter(time: PlaybackManager.shared.currentTime)

        NotificationCenter.default.post(name: Constants.Notifications.podcastChaptersDidUpdate, object: nil)
    }
}
