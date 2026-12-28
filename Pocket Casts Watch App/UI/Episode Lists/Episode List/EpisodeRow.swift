import PocketCastsDataModel
import SwiftUI

struct EpisodeRow: View {
    @ObservedObject var viewModel: EpisodeRowViewModel
    let showArtwork: Bool
    private let progressScale: CGFloat = 0.3
    private let iconSize: CGFloat = 12
    private let artworkSize: CGFloat = 26

    var body: some View {
        Group {
            if showArtwork {
                iconLayout
            } else {
                textOnlyLayout
            }
        }
        .font(.dynamic(size: 13))
        .multilineTextAlignment(.leading)
        .accessibilityLabel(viewModel.accessibilityInfo)
        // A list reload can replace the view model without the row appearing again, so `onAppear` isn't enough
        .onChange(of: ObjectIdentifier(viewModel), initial: true) {
            viewModel.hydrate()
        }
    }

    var iconLayout: some View {
        HStack(alignment: .top, spacing: 5) {
            VStack(alignment: .trailing) {
                CachedImage(url: viewModel.episode.smallImageUrl, cornerRadius: 2.3)
                    .frame(width: artworkSize, height: artworkSize)
                    .clipped()

                indicators
                    .frame(minHeight: iconSize)
            }

            VStack(alignment: .leading) {
                titleLabel
                infoLabel
            }
        }
    }

    var textOnlyLayout: some View {
        VStack(alignment: .leading) {
            titleLabel
            HStack {
                indicators
                infoLabel
            }
        }
    }

    var titleLabel: some View {
        Text(viewModel.episode.title ?? "")
            .frame(maxWidth: .infinity, alignment: .leading)
            .lineLimit(2)
    }

    var infoLabel: some View {
        Text(viewModel.displayInfo)
            .foregroundColor(.subheadlineText)
    }

    var indicators: some View {
        HStack(spacing: 2) {
            if viewModel.inUpNext {
                Image("upnext_status", bundle: Bundle.watchAssets)
                    .resizable()
                    .frame(width: iconSize, height: iconSize)
            } else if showArtwork {
                Spacer()
                    .frame(width: iconSize, height: iconSize)
            }

            if let downloadStatusIconName = viewModel.downloadStatusIconName {
                Image(downloadStatusIconName)
                    .resizable()
                    .frame(width: iconSize, height: iconSize)
            } else if viewModel.isDownloading {
                ProgressView()
                    .scaleEffect(x: progressScale, y: progressScale, anchor: .center)
                    .frame(width: iconSize, height: iconSize)
            } else if showArtwork {
                Spacer()
                    .frame(width: iconSize, height: iconSize)
            }
        }
    }
}

struct EpisodeRow_Previews: PreviewProvider {
    static var previews: some View {
        EpisodeRow(viewModel: EpisodeRowViewModel(episode: Episode()), showArtwork: false)
            .previewDevice(.largeWatch)
            .previewLayout(.sizeThatFits)
    }
}
