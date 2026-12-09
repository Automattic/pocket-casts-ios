import SwiftUI
import Kingfisher

struct PlaylistArtworkView: View {
    struct ImageItem: Equatable {
        let id: String
        let url: URL
    }

    @EnvironmentObject var theme: Theme
    let items: [ImageItem]

    private let cornerRadius: CGFloat

    init(
        items: [ImageItem],
        cornerRadius: CGFloat = 4
    ) {
        self.items = items
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Rectangle()
                    .foregroundColor(theme.primaryUi05)
                if items.isEmpty {
                    Image("playlist_list_icon")
                        .resizable()
                        .renderingMode(.template)
                        .foregroundColor(theme.primaryIcon03)
                        .frame(width: size.width * 0.4, height: size.height * 0.4)
                } else {
                    switch items.count {
                    case 4:
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                artwork(items[0])
                                    .frame(width: size.width / 2, height: size.height / 2)
                                    .clipped()
                                artwork(items[1])
                                    .frame(width: size.width / 2, height: size.height / 2)
                                    .clipped()
                            }
                            HStack(spacing: 0) {
                                artwork(items[2])
                                    .frame(width: size.width / 2, height: size.height / 2)
                                    .clipped()
                                artwork(items[3])
                                    .frame(width: size.width / 2, height: size.height / 2)
                                    .clipped()
                            }
                        }
                    default:
                        artwork(items[0])
                            .frame(width: size.width, height: size.height)
                            .clipped()
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.artworkCornerRadius(cornerRadius)))
            .id(Theme.paperBlackAndWhiteArtwork)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.accessibilityPlaylistImage)
    }

    private func artwork(_ item: ImageItem) -> AsyncImageView {
        AsyncImageView(url: item.url, cacheKey: item.id, imageModifier: PaperArtworkModifier())
    }
}
