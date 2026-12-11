import Kingfisher
import PocketCastsDataModel
import PocketCastsUtils
import SwiftUI

/// Paper sets an episode like a newspaper's lead story: a headline, the standfirst and the episode's
/// actions. The artwork sits beside the headline, or beside the standfirst on the show's own page
struct PaperEpisodeHeaderView<Actions: View>: View {
    let episode: Episode
    /// Left out on the show's own page
    var show: String?
    var standfirst: String?
    var onShow: (() -> Void)?
    @ViewBuilder let actions: Actions

    @EnvironmentObject private var theme: Theme
    @State private var episodeArtworkURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(DateFormatHelper.shared.longLocalizedFormat(episode.publishedDate).localizedUppercase)
                        .font(size: 11, style: .caption2, weight: .semibold)
                        .foregroundStyle(theme.primaryText02)

                    Text(episode.displayableTitle())
                        .font(.custom("Charter-Bold", size: show == nil ? 29 : 26, relativeTo: .title))
                        .foregroundStyle(theme.primaryText01)
                        .accessibilityAddTraits(.isHeader)

                    if let show, let onShow {
                        Button(action: onShow) {
                            Text(show)
                                .font(size: 14, style: .footnote, design: .serif)
                                .italic()
                                .foregroundStyle(theme.primaryText02)
                                .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if show != nil {
                    artwork(size: 96)
                }
            }

            // The show's own page already has its cover at the top
            let sideArtwork = show == nil && episodeArtworkURL != nil
            if standfirst != nil || sideArtwork {
                HStack(alignment: .top, spacing: 14) {
                    Text(standfirst ?? "")
                        .font(size: 15, style: .subheadline, design: .serif)
                        .foregroundStyle(theme.primaryText02)
                        .lineLimit(sideArtwork ? 5 : 3)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if sideArtwork {
                        artwork(size: 106)
                            .padding(.top, 3)
                    }
                }
            }

            actions
        }
        .padding(.horizontal, 16)
        .fixedSize(horizontal: false, vertical: true)
        .task(id: episode.uuid) {
            episodeArtworkURL = try? await ShowInfoCoordinator.shared.loadEpisodeArtworkUrl(podcastUuid: episode.podcastUuid, episodeUuid: episode.uuid)
        }
    }

    /// The episode's own picture where the feed has one
    private func artwork(size: CGFloat) -> some View {
        Group {
            if let episodeArtworkURL {
                KFImage(episodeArtworkURL)
                    .placeholder { EpisodeImage(episode: episode, size: .page) }
                    .imageModifier(PaperArtworkModifier())
                    .resizable()
                    .scaledToFill()
            } else {
                EpisodeImage(episode: episode, size: .page)
            }
        }
        .frame(width: size, height: size)
        .clipped()
    }
}
