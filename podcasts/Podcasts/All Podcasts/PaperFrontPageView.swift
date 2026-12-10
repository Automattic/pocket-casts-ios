import PocketCastsDataModel
import PocketCastsUtils
import SwiftUI

/// A new episode as Paper's front page runs it
struct PaperStory: Identifiable, Equatable {
    let id: String
    let podcastUuid: String
    let headline: String
    let show: String
    var standfirst: String?
    let length: String

    var byline: String { "\(show) · \(length)" }

    /// The newest unplayed episodes of the followed shows, one per show
    static func latest(limit: Int = 3) -> [PaperStory] {
        let episodes = DataManager.shared.findEpisodesWhere(
            customWhere: "podcast_id IN (SELECT id FROM \(DataManager.podcastTableName) WHERE subscribed = 1) AND playingStatus = ? AND archived = 0 ORDER BY publishedDate DESC LIMIT 40",
            arguments: [PlayingStatus.notPlayed.rawValue]
        )

        var shows = Set<String>()
        var stories = [PaperStory]()
        for episode in episodes where stories.count < limit && !shows.contains(episode.podcastUuid) {
            guard let story = PaperStory(episode: episode) else { continue }

            shows.insert(episode.podcastUuid)
            stories.append(story)
        }
        return stories
    }

    private init?(episode: Episode) {
        guard let podcast = DataManager.shared.findPodcast(uuid: episode.podcastUuid) else { return nil }

        id = episode.uuid
        podcastUuid = episode.podcastUuid
        headline = episode.displayableTitle()
        show = podcast.title ?? ""
        length = TimeFormatter.shared.multipleUnitFormattedShortTime(time: episode.duration)
    }
}

/// What Paper puts above the library: a lead story, two shorter ones and a rule over your shows
struct PaperFrontPageView: View {
    let stories: [PaperStory]
    let horizontalPadding: CGFloat
    let onSelect: (PaperStory) -> Void

    @EnvironmentObject private var theme: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let lead = stories.first {
                story(lead) { leadStory(lead) }
            }

            let briefs = Array(stories.dropFirst())
            if !briefs.isEmpty {
                rule(opacity: 0.2)

                HStack(alignment: .top, spacing: 14) {
                    ForEach(briefs) { brief in
                        if brief.id != briefs.first?.id {
                            Rectangle()
                                .fill(theme.primaryText01.opacity(0.2))
                                .frame(width: 1)
                        }
                        story(brief) { shortStory(brief) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 2) {
                rule()
                rule()
            }

            Text(L10n.paperFrontPageShows)
                .font(size: 17, style: .headline, weight: .bold, design: .serif)
                .foregroundStyle(theme.primaryText01)
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, 12)
        // The collection view asks for the height by proposing none, which would squeeze every text to a line
        .fixedSize(horizontal: false, vertical: true)
    }

    private func story(_ story: PaperStory, @ViewBuilder content: () -> some View) -> some View {
        Button {
            onSelect(story)
        } label: {
            content()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func leadStory(_ story: PaperStory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 14) {
                Text(story.headline)
                    .font(size: 26, style: .title, weight: .bold, design: .serif)
                    .foregroundStyle(theme.primaryText01)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)

                PodcastImage(uuid: story.podcastUuid, size: .grid)
                    .frame(width: 96, height: 96)
            }

            if let standfirst = story.standfirst {
                Text(standfirst)
                    .font(size: 15, style: .subheadline, design: .serif)
                    .foregroundStyle(theme.primaryText02)
                    .lineLimit(3)
            }

            byline(story)
        }
    }

    private func shortStory(_ story: PaperStory) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(story.headline)
                .font(size: 16, style: .callout, weight: .semibold, design: .serif)
                .foregroundStyle(theme.primaryText01)
                .lineLimit(3)

            byline(story)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func byline(_ story: PaperStory) -> some View {
        Text(story.byline)
            .font(size: 13, style: .footnote, design: .serif)
            .italic()
            .foregroundStyle(theme.primaryText02)
            .lineLimit(1)
    }

    private func rule(opacity: Double = 1) -> some View {
        Rectangle()
            .fill(theme.primaryText01.opacity(opacity))
            .frame(height: 1)
    }
}
