import SwiftUI
import PocketCastsDataModel

struct FilesView: View {

    @State private var model = FilesViewModel()
    @Namespace private var rowNamespace
    @FocusState private var rowFocus: EpisodeRowFocus?

    var body: some View {
        ZStack {
            switch model.state {
            case .loading:
                ProgressView()
            case .ready:
                episodeList
            case .empty:
                emptyView
            }
        }
        .task {
            Analytics.track(.uploadedFilesShown)
            model.load()
        }
        .remotePlayPause()
    }

    private var episodeList: some View {
        List {
            Section {
                ForEach(model.episodes) { episode in
                    EpisodeRowWithActions(model: episode, focus: $rowFocus)
                        .prefersDefaultFocus(episode.id == model.episodes.first?.id, in: rowNamespace)
                        .frame(width: 1160)
                }
            } header: {
                HStack(alignment: .center, spacing: 8) {
                    Text(L10n.files)
                        .font(.title2)
                        .foregroundStyle(Color.pcTextPrimary)
                    Spacer()
                    sortMenu
                }
                .frame(width: 1160)
                .padding(.vertical)
                // Lets an "up" press from anywhere on the first row reach the
                // right-aligned sort button.
                .focusSection()
            }
            .focusScope(rowNamespace)
        }
    }

    private var sortMenu: some View {
        Menu {
            Section(L10n.sortBy) {
                ForEach(UploadedSort.allCases, id: \.self) { order in
                    Button {
                        model.setSortOrder(order)
                    } label: {
                        if model.sortOrder == order {
                            Label(order.description, systemImage: "checkmark")
                        } else {
                            Text(order.description)
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .accessibilityLabel(L10n.sortBy)
        }
        .buttonStyle(MoreButtonStyle())
    }

    private var emptyView: some View {
        ContentUnavailableView {
            Text(L10n.tvFilesEmptyTitle)
        } description: {
            Text(L10n.tvFilesEmptySubtitle)
        }
    }
}

#Preview {
    FilesView()
        .environment(AppCoordinator())
        .environment(MainTabViewModel())
}
