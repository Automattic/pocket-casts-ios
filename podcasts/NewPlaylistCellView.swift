import SwiftUI
import PocketCastsDataModel

struct NewPlaylistCellView: View {
    @EnvironmentObject var theme: Theme
    @ObservedObject var viewModel: NewPlaylistCellViewModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var imageSize: CGFloat = 56

    private var title: String {
        switch viewModel.displayType {
        case .addNew:
            return L10n.playlistsDefaultNewPlaylist
        default:
            return viewModel.playlistName
        }
    }

    private var subtitle: String? {
        switch viewModel.displayType {
        case .check:
            return L10n.playlistEpisodeCount(viewModel.episodesCount)
        case .toggle, .count, .plain:
            if viewModel.isSmartPlaylist {
                return L10n.smartPlaylist
            }
            return nil
        default:
            return nil
        }
    }

    init(
        viewModel: NewPlaylistCellViewModel
    ) {
        self.viewModel = viewModel
    }

    var body: some View {
        HStack(spacing: 12.0) {
            if viewModel.displayType == .addNew {
                ZStack {
                    Rectangle()
                        .foregroundColor(theme.primaryUi05)
                    Image("add-playlist")
                        .renderingMode(.template)
                        .foregroundColor(theme.primaryInteractive01)
                }
                .cornerRadius(4)
                .clipped()
                .frame(width: imageSize, height: imageSize)
                .padding(.leading, 16.0)
            } else {
                PlaylistArtworkView(items: viewModel.images)
                    .frame(width: imageSize, height: imageSize)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2.0) {
                Text(title)
                    .foregroundStyle(theme.primaryText01)
                    .font(size: 15.0, style: .subheadline, weight: theme.usesSerifText ? .bold : .medium, design: theme.usesSerifText ? .serif : nil)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    subtitleView(text: subtitle)
                        .lineLimit(2)
                }
                if dynamicTypeSize.isAccessibilitySize {
                    accesoryView()
                }
            }
            Spacer()
            if !dynamicTypeSize.isAccessibilitySize {
                accesoryView()
            }
        }
        .accessibilityElement(children: .combine)
        .background(.clear)
    }

    private func subtitleView(text: String) -> some View {
        Text(text)
            .foregroundStyle(theme.primaryText02)
            .font(size: 14.0, style: .footnote, weight: .regular)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func accesoryView() -> some View {
        switch viewModel.displayType {
        case .count:
            HStack(spacing: 5.0) {
                subtitleView(text: "\(viewModel.episodesCount)")
                    .lineLimit(1)
                    .accessibilityLabel(L10n.playlistEpisodeCount(viewModel.episodesCount))
            }
        default:
            EmptyView()
        }
    }
}

#Preview {
    struct PreviewWrapper: View {
        typealias DisplayType = NewPlaylistCellViewModel

        @EnvironmentObject var theme: Theme

        var body: some View {
            List {
                NewPlaylistCellView(
                    viewModel: viewModel(modify: { vm in
                        vm.playlistName = "Test"
                        vm.isSmartPlaylist = true
                        vm.episodesCount = 123
                    })
                )
                .frame(width: 350, height: 81)
                .background(.white)
                .listRowSeparator(.hidden)
            }
        }

        private func viewModel(modify: (NewPlaylistCellViewModel) -> Void) -> NewPlaylistCellViewModel {
            let vm = NewPlaylistCellViewModel()
            modify(vm)
            return vm
        }
    }
    return PreviewWrapper()
        .environmentObject(Theme.shared)
}
