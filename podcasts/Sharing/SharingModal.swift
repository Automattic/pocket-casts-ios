import PocketCastsDataModel
import SwiftUI
import PocketCastsUtils
import EndOfYear
import CoreMedia

@MainActor
enum SharingModal {

    /// Share options including which type of content will be shared
    enum Option {
        case episode(Episode)
        case podcast(Podcast)
        case currentPosition(Episode, TimeInterval)
        case bookmark(Episode, TimeInterval)
        case clip(Episode, TimeInterval)
        case clipShare(Episode, ClipTime, ShareImageStyle)

        enum Constants {
            static let exportedAssetScale: CGFloat = 3
        }

        var buttonTitle: String {
            switch self {
            case .episode:
                L10n.episode
            case .currentPosition, .bookmark:
                L10n.shareCurrentPosition
            case .podcast:
                L10n.podcastSingular
            case .clip, .clipShare:
                L10n.clip
            }
        }

        func shareTitle(style: ShareImageStyle) -> String {
            switch self {
            case .episode:
                L10n.shareEpisode
            case .currentPosition(_, let time), .bookmark(_, let time):
                L10n.shareEpisodeAt(TimeFormatter.shared.playTimeFormat(time: time))
            case .podcast:
                L10n.sharePodcast
            case .clip:
                switch style {
                case .audio:
                    L10n.createAudioClipTitle
                default:
                    L10n.createClip
                }
            case .clipShare:
                L10n.shareClip
            }
        }

        static func allCases(episode: Episode?, podcast: Podcast, currentTime: TimeInterval) -> [Option] {
            if let episode {
                [
                    .episode(episode),
                    .podcast(podcast),
                    .currentPosition(episode, currentTime),
                    .clip(episode, currentTime)
                ]
            } else {
                [
                    .podcast(podcast)
                ]
            }
        }
    }

    /// - Parameter usePlayerStyle: When `true` the options picker uses the dark player colors (e.g. from the Now Playing screen).
    ///   When `false` it uses the app theme, matching the other option pickers.
    /// - Parameter popoverAnchor: When set, the options are shown in a popover pointing at this view instead of a sheet.
    static func showModal(episode: Episode, from source: AnalyticsSource, in viewController: UIViewController, usePlayerStyle: Bool = true, themeOverride: Theme.ThemeType? = nil, popoverAnchor: UIView? = nil) {
        guard let podcast = episode.parentPodcast() else {
            assertionFailure("Podcast should exist for episode")
            return
        }
        showModal(podcast: podcast, episode: episode, from: source, in: viewController, usePlayerStyle: usePlayerStyle, themeOverride: themeOverride, popoverAnchor: popoverAnchor)
    }

    static func showModal(podcast: Podcast, episode: Episode?, from source: AnalyticsSource, in viewController: UIViewController, usePlayerStyle: Bool = true, themeOverride: Theme.ThemeType? = nil, popoverAnchor: UIView? = nil) {

        if podcast.isPrivate {
            Toast.show(L10n.sharePodcastPrivateNotAvailable)
            return
        }

        let optionPicker: OptionsPicker
        if usePlayerStyle {
            let colors = OptionsPickerRootController.Colors(title: UIColor.white.withAlphaComponent(0.5), background: PlayerColorHelper.playerBackgroundColor01())
            optionPicker = OptionsPicker(title: L10n.share.uppercased(), themeOverride: .dark, colors: colors)
        } else {
            optionPicker = OptionsPicker(title: L10n.share.uppercased(), themeOverride: themeOverride)
        }

        let timeInterval: Double
        if PlaybackManager.shared.currentEpisode?.uuid == episode?.uuid {
            timeInterval = PlaybackManager.shared.currentTime
        } else {
            timeInterval = episode?.playedUpTo ?? 0
        }

        let actions: [OptionAction] = Option.allCases(episode: episode, podcast: podcast, currentTime: timeInterval).map { option in
                .init(label: option.buttonTitle, action: {
                    show(option: option, from: source, in: viewController)
            })
        }
        optionPicker.addActions(actions)

        if let vc = (viewController as? EpisodeDetailViewController),
           let fileAction = vc.episodeFileAction(from: .zero) {
            optionPicker.addAction(action: fileAction)
        }

        optionPicker.present(from: viewController, popoverAnchor: popoverAnchor)
    }

    static func show(option: Option, from source: AnalyticsSource, in viewController: UIViewController) {

        if option.podcast.isPrivate {
            Toast.show(L10n.sharePodcastPrivateNotAvailable)
            return
        }

        let sharingDestinations: [ShareDestination] = ShareDestination.displayedApps + [.copyLink, .systemSheet(vc: viewController)]
        let sharingView = SharingView(destinations: sharingDestinations, selectedOption: option, source: source)
        let modalView = ModalView {
            sharingView
        } dismissAction: {
            Analytics.track(.shareScreenCloseButtonTapped)
            viewController.dismiss(animated: true)
        }
        .background(Color(PlayerColorHelper.playerBackgroundColor01()))

        let hostingController = ThemedHostingController(rootView: modalView, theme: Theme(previewTheme: .contrastLight))
        viewController.present(hostingController, animated: true)
    }
}

extension SharingModal.Option {

    private var description: String? {
        switch self {
        case .episode(let episode), .currentPosition(let episode, _), .clip(let episode, _), .clipShare(let episode, _, _), .bookmark(let episode, _):
            episode.parentPodcast()?.title
        case .podcast(let podcast):
            [podcast.episodeCount, podcast.frequency].compactMap { $0 }.joined(separator: " ⋅ ")
        }
    }

    private var title: String? {
        switch self {
        case .episode(let episode), .currentPosition(let episode, _), .clip(let episode, _), .clipShare(let episode, _, _), .bookmark(let episode, _):
            episode.title
        case .podcast(let podcast):
            podcast.title
        }
    }

    private var name: String? {
        switch self {
        case .episode(let episode), .currentPosition(let episode, _), .clip(let episode, _), .clipShare(let episode, _, _), .bookmark(let episode, _):
            if let date = episode.publishedDate {
                return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted))
            } else {
                return ""
            }
        case .podcast(let podcast):
            return podcast.author
        }
    }

    fileprivate var podcast: Podcast {
        switch self {
        case .episode(let episode), .currentPosition(let episode, _), .clip(let episode, _), .clipShare(let episode, _, _), .bookmark(let episode, _):
            return episode.parentPodcast()!
        case .podcast(let podcast):
            return podcast
        }
    }

    private var episode: Episode? {
        switch self {
        case .episode(let episode), .currentPosition(let episode, _), .clip(let episode, _), .clipShare(let episode, _, _), .bookmark(let episode, _):
            episode
        default:
            nil
        }
    }

    func imageInfo(episodeArtworkUrl: URL? = nil) -> ShareImageInfo {
        let gradient = Gradient(colors: [
            Color(uiColor: ColorManager.lightThemeTint(for: podcast)),
            Color(uiColor: UIColor.calculateColor(orgColor: UIColor.black, overlayColor: ColorManager.lightThemeTint(for: podcast).withAlphaComponent(0.8))),
        ])
        let artwork = episodeArtworkUrl ?? ImageManager.shared.podcastUrl(imageSize: .page, uuid: podcast.uuid)
        let imageInfo = ShareImageInfo(name: name ?? "",
                                       title: title ?? "",
                                       description: description ?? "",
                                       artwork: artwork,
                                       gradient: gradient)
        return imageInfo
    }

    func loadEpisodeArtworkUrl() async -> URL? {
        guard Settings.loadEmbeddedImages, let episode else { return nil }
        return try? await ShowInfoCoordinator.shared.loadEpisodeArtworkUrl(
            podcastUuid: episode.podcastUuid,
            episodeUuid: episode.uuid
        )
    }

    @MainActor
    func shareData(style: ShareImageStyle, destination: ShareDestination, clipUUID: String, progress: Binding<Float?>) async throws -> [ActivityItemSourceItem] {
        let url = URL(string: shareURL) as NSURL?
        let episodeArtwork = await loadEpisodeArtworkUrl()
        let info = imageInfo(episodeArtworkUrl: episodeArtwork)

        let media: Any?
        switch self {
        case .clipShare(let episode, let clipTime, _):
            media = try await mediaData(imageInfo: info, style: style, episode: episode, clipTime: clipTime, destination: destination, clipUUID: clipUUID, scale: Constants.exportedAssetScale, progress: progress)
        default:
            let size: CGSize
            switch destination {
            case .instagram:
                size = CGSize(width: style.videoSize.width, height: style.videoSize.height)
            default:
                size = CGSize(width: style.previewSize.width, height: style.previewSize.height)
            }
            media = ShareImageView(info: info, style: style, angle: .constant(0)).frame(width: size.width, height: size.height).snapshot(scale: Constants.exportedAssetScale)
        }

        return [url.map { ActivityItemSourceItem(item: $0, disallowedActivityTypes: [.airDrop]) },
                media.map { ActivityItemSourceItem(item: $0) }].compactMap({ $0 })
    }

    @MainActor
    func mediaData(imageInfo: ShareImageInfo, style: ShareImageStyle, episode: Episode, clipTime: ClipTime, destination: ShareDestination, clipUUID: String, scale: CGFloat, progress: Binding<Float?>) async throws -> Any? {
        let nsProgress = Progress(totalUnitCount: 100)
        let observation = nsProgress.publisher(for: \.fractionCompleted).receive(on: DispatchQueue.main).sink(receiveValue: { fractionCompleted in
            guard Task.isCancelled == false && nsProgress.isCancelled == false else { return }
            progress.wrappedValue = Float(fractionCompleted)
        })

        defer {
            observation.cancel()
        }

        progress.wrappedValue = 0.01

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("video_export-\(clipUUID)-\(style.hashValue)-\(clipTime.start)-\(clipTime.end)-\(destination.hashValue)", conformingTo: .mpeg4Movie)
        let fileURL: URL
        if FileManager.default.fileExistsAtURL(url) {
            fileURL = url
        } else {
            fileURL = try await destination.export(info: imageInfo,
                                            style: style,
                                            episode: episode,
                                            startTime: CMTime(seconds: clipTime.start, preferredTimescale: 600),
                                            duration: CMTime(seconds: clipTime.end - clipTime.start, preferredTimescale: 600),
                                            scale: scale,
                                            progress: nsProgress,
                                            to: url
            )
        }

        progress.wrappedValue = nil

        if destination == .instagram {
            return try? Data(contentsOf: fileURL) // For some reason, I couldn't get this to work with just a URL
        } else {
            let components = [
                episode.parentPodcast()?.title,
                episode.title,
                "\(clipTime.start.secondsFormatted())-\(clipTime.end.secondsFormatted())"
            ].compactMap { $0 }

            let fileName = components.joined(separator: " - ").appending(".\(fileURL.pathExtension)").sanitizedFileName()
            var newURL = fileURL
            newURL.deleteLastPathComponent()
            newURL.appendPathComponent(fileName)

            if FileManager.default.fileExistsAtURL(newURL) {
                try FileManager.default.removeItem(at: newURL)
            }
            try FileManager.default.copyItem(at: fileURL, to: newURL)
            return newURL as NSURL // Third party apps need URLs and won't accept Data
        }
    }

    var shareURL: String {
        let formatter = SignificantDigitsFormatStyle(significantDigits: 4)
        switch self {
        case .episode(let episode):
            return episode.shareURL
        case .podcast(let podcast):
            return podcast.shareURL
        case .currentPosition(let episode, let timeInterval):
            return episode.shareURL + "?t=\(round(timeInterval))"
        case .bookmark(let episode, let timeInterval):
            return episode.shareURL + "?t=\(round(timeInterval))"
        case .clip(let episode, let timeInterval):
            return episode.shareURL + "?t=\(round(timeInterval))"
        case .clipShare(let episode, let clipTime, _):
            return episode.shareURL + "?t=\(clipTime.start.formatted(formatter)),\(clipTime.end.formatted(formatter))"
        }
    }
}

fileprivate extension Podcast {
    var episodeCount: String? {
        let count = PodcastManager.episodeCount(for: self, excludeArchive: false)
        guard count > 0 else {
            return nil
        }
        return L10n.episodeCountPluralFormat(count)
    }

    var frequency: String? {
        guard let frequency = episodeFrequency?.lowercased(), frequency != "unknown" else {
            return nil
        }
        return L10n.paidPodcastReleaseFrequencyFormat(frequency)
    }
}

fileprivate extension TimeInterval {
    func secondsFormatted() -> String {
        String(format: "%.3f", self)
    }
}
