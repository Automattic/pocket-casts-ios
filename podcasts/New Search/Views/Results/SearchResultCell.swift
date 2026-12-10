import SwiftUI
import PocketCastsServer
import PocketCastsDataModel
import PocketCastsUtils

struct SearchResultCell: View {
    @EnvironmentObject var theme: Theme
    @EnvironmentObject var searchAnalyticsHelper: SearchAnalyticsHelper
    @EnvironmentObject var searchHistory: SearchHistoryModel

    @StateObject var model: SearchResultCellModel

    let played: Bool
    let showDivider: Bool
    let showPodcastSubscribeButton: Bool
    let showEpisodeAddButton: Bool
    let isSelectionEnabled: Bool
    let episodeAddAction: (() -> Void)?
    let cellStyle: ListCellButtonStyle
    let action: (() -> Void)?

    init(episode: EpisodeSearchResult?, result: PodcastFolderSearchResult?, played: Bool = false, showDivider: Bool = true, showPodcastSubscribeButton: Bool = true, showEpisodeAddButton: Bool = false, episodeAddAction: (() -> Void)? = nil, isSelectionEnabled: Bool = true, cellStyle: ListCellButtonStyle = .init(), action: (() -> Void)? = nil) {
        self.played = episode != nil && played
        self.showDivider = showDivider
        self.showPodcastSubscribeButton = showPodcastSubscribeButton
        self.showEpisodeAddButton = showEpisodeAddButton
        self.isSelectionEnabled = isSelectionEnabled
        self.episodeAddAction = episodeAddAction
        self.cellStyle = cellStyle
        self._model = StateObject<SearchResultCellModel>(wrappedValue: SearchResultCellModel(episode: episode, podcastFolder: result))
        self.action = action
    }

    /// Played and archived state come from the local database, since the search result doesn't know them.
    /// Rows with an add button keep their look, so the button doesn't appear disabled.
    var isPlayed: Bool {
        played || (!showEpisodeAddButton && model.isPlayed)
    }

    var isArchived: Bool {
        model.episode?.state == .archived || (!showEpisodeAddButton && model.isArchived)
    }

    var episodeStateIcon: String? {
        if model.episode?.state == .unavailable {
            return "option-cross-circle"
        }
        return isArchived ? "list_archived" : nil
    }

    var episodeStateText: String? {
        if model.episode?.state == .unavailable {
            return L10n.podcastUnavailable
        }
        return isArchived ? L10n.podcastArchived : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            tappableContent
            dividerContent
        }
        .listRowInsets(showDivider ? nil : EdgeInsets()) // Clears out edge insets when dividers are not shown. Otherwise selection state is too small
    }

    private func performDefaultAction() {
        if let episode = model.episode {
            NavigationManager.shared.navigateTo(NavigationManager.episodePageKey, data: [NavigationManager.episodeUuidKey: episode.uuid, NavigationManager.podcastKey: episode.podcastUuid])
            searchHistory.add(episode: episode)
            searchAnalyticsHelper.trackResultTapped(episode)
        } else if let result = model.podcastFolder {
            result.navigateTo()
            searchHistory.add(podcast: result)
            searchAnalyticsHelper.trackResultTapped(result)
        }
    }
}

private extension SearchResultCell {
    func triggerSelectionAction() {
        if let action {
            action()
        } else {
            performDefaultAction()
        }
    }

    var disabledBackgroundColor: Color {
        AppTheme.colorForStyle(cellStyle.backgroundStyle, themeOverride: theme.activeTheme).color
    }

    func subtitle(for result: PodcastFolderSearchResult) -> String {
        if result.kind == .folder {
            guard let folder = DataManager.shared.findFolder(uuid: result.uuid) else {
                return L10n.folder
            }
            let count = DataManager.shared.countOfPodcastsInFolder(folder: folder)
            return L10n.podcastCount(count)
        }

        return result.authorToDisplay
    }

    var baseContentPadding: EdgeInsets {
        if !showDivider {
            // We need to re-add padding, especially in the case where showDivider is false since EdgeInsets are cleared.
            return EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        }
        return EdgeInsets(top: 12, leading: 8, bottom: 0, trailing: 8)
    }

    var contentPadding: EdgeInsets {
        let base = baseContentPadding
        return EdgeInsets(top: base.top, leading: base.leading, bottom: showDivider ? 0 : base.bottom, trailing: base.trailing)
    }

    var dividerPadding: EdgeInsets {
        let base = baseContentPadding
        return EdgeInsets(top: 0, leading: base.leading, bottom: 0, trailing: base.trailing)
    }

    var dividerSpacing: CGFloat {
        12
    }

    @ViewBuilder
    var tappableContent: some View {
        rowContent.background {
            if isSelectionEnabled {
                Button(action: triggerSelectionAction) {
                    Color.clear
                }
            }
            else {
                disabledBackgroundColor
            }
        }
    }

    @ViewBuilder
    var dividerContent: some View {
        if showDivider {
            ThemedDivider()
                .padding(.leading, dividerPadding.leading)
                .padding(.trailing, dividerPadding.trailing)
        }
    }

    var episodeIsAvailable: Bool {
        model.episode != nil && model.episode?.state != .unavailable
    }

    var rowContent: some View {
        HStack(spacing: 12) {
            (model.episode?.podcastUuid ?? model.podcastFolder?.uuid).map {
                SearchEntryImage(uuid: $0, kind: model.podcastFolder?.kind)
            }

            VStack(alignment: .leading, spacing: 2) {
                if let episode = model.episode {
                    Text(DateFormatHelper.shared.tinyLocalizedFormat(episode.publishedDate).localizedUppercase)
                        .font(style: .footnote, weight: .bold)
                        .foregroundColor(AppTheme.color(for: .primaryText02, theme: theme))
                    Text(episode.title)
                        .font(style: .subheadline, weight: .medium)
                        .foregroundColor(AppTheme.color(for: .primaryText01, theme: theme))
                        .lineLimit(2)
                    HStack(spacing: 4) {
                        if let icon = episodeStateIcon {
                            Image(icon)
                                .renderingMode(.template)
                        }
                        if let stateText = episodeStateText {
                            Text(stateText)
                            Text("•")
                        }
                        Text(TimeFormatter.shared.multipleUnitFormattedShortTime(time: TimeInterval(episode.duration ?? 0)))
                    }
                    .font(style: .caption, weight: .semibold)
                    .foregroundColor(AppTheme.color(for: .primaryText02, theme: theme))
                    .lineLimit(1)
                } else if let result = model.podcastFolder {
                    ExplicitBadgeHelper.inlineTitle(result.titleToDisplay, isExplicit: result.kind == .podcast && result.resolvedIsExplicit, theme: theme.activeTheme)
                        .font(style: .subheadline, weight: .medium)
                        .foregroundColor(AppTheme.color(for: .primaryText01, theme: theme))
                        .lineLimit(2)
                    Text(subtitle(for: result))
                        .font(style: .caption, weight: .semibold)
                        .foregroundColor(AppTheme.color(for: .primaryText02, theme: theme))
                        .lineLimit(1)
                }
            }
            .allowsHitTesting(false)
            Spacer()
            if episodeIsAvailable {
                if isPlayed {
                    Image("list_played", bundle: nil)
                        .resizable()
                        .renderingMode(.template)
                        .foregroundStyle(AppTheme.episodeCellPlayedIndicatorColor.color)
                        .frame(width: 48, height: 48)
                } else if !showEpisodeAddButton {
                    ZStack {
                        if model.showsLoadingSpinner {
                            ProgressView()
                                .tint(AppTheme.color(for: .primaryIcon01, theme: theme))
                        } else {
                            EpisodeActionButton(model: self.model)
                        }
                    }
                    .allowsHitTesting(!model.isLoadingEpisode)
                    .frame(width: 48, height: 48)
                }
                if showEpisodeAddButton {
                    Button(action: {
                        (episodeAddAction ?? action)?()
                    }) {
                        Image("plus-circle")
                            .resizable()
                            .renderingMode(.template)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 32, height: 32)
                    .foregroundColor(theme.primaryInteractive01)
                    .accessibilityHidden(true)
                }
            } else if showPodcastSubscribeButton, let result = model.podcastFolder, result.kind == .podcast {
                SubscribeButtonView(podcastUuid: result.uuid, source: searchAnalyticsHelper.source)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if episodeIsAvailable {
                if showEpisodeAddButton {
                    Button(L10n.accessibilityPlaylistAddEpisode) {
                        (episodeAddAction ?? action)?()
                    }
                }
            }
        }
        .opacity(isPlayed || isArchived || model.episode?.state?.isNormal == false ? 0.5 : 1.0)
        .padding(.top, contentPadding.top)
        .padding(.leading, contentPadding.leading)
        .padding(.trailing, contentPadding.trailing)
        .padding(.bottom, showDivider ? dividerSpacing : contentPadding.bottom)
    }
}

extension PodcastFolderSearchResult {
    var titleToDisplay: String {
        title ?? ""
    }

    var authorToDisplay: String {
        author ?? ""
    }

    var resolvedIsExplicit: Bool {
        if let explicit {
            return explicit
        }
        return DataManager.shared.findPodcast(uuid: uuid)?.isExplicit ?? false
    }
}

struct EpisodeActionButton: UIViewRepresentable {

    @EnvironmentObject var theme: Theme

    @ObservedObject var model: SearchResultCellModel

    func makeUIView(context: Context) -> MainEpisodeActionView {
        let view = MainEpisodeActionView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    func updateUIView(_ view: MainEpisodeActionView, context: Context) {
        guard let episodeUUID = model.episode?.uuid else {
            return
        }
        let episode: BaseEpisode
        if let realEpisode = model.realEpisode {
            episode = realEpisode
        } else {
            episode = Episode()
            episode.uuid = episodeUUID
        }
        episode.uuid = episodeUUID
        view.delegate = model
        view.populateFrom(episode: episode)
        view.tintColor = AppTheme.colorForStyle(.primaryIcon01, themeOverride: theme.activeTheme)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: MainEpisodeActionView, context: Context) -> CGSize? {
        // Use the proposal, uiView's intrinsic size, or custom logic
        if let width = proposal.width, let height = proposal.height {
            return CGSize(width: width, height: height)
        }
        // Or, to use the UIKit view's intrinsic content size:
        return uiView.intrinsicContentSize
    }
}
