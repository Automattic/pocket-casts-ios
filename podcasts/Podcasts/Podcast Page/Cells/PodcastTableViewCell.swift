import SwiftUI
import PocketCastsServer
import PocketCastsDataModel

final class PodcastTableViewCell: ThemeableCell {
    static var reuseIdentifier: String = "PodcastTableViewCell"
    private var viewModel: PodcastCellViewModel?

    override func prepareForReuse() {
        super.prepareForReuse()
        contentConfiguration = nil
        viewModel = nil
    }

    func configure(with viewModel: PodcastCellViewModel) {
        self.selectedStyle = .primaryUi02Active

        self.viewModel = viewModel

        self.contentConfiguration = UIHostingConfiguration {
            PodcastTableCellView(viewModel: viewModel)
                .environmentObject(Theme.shared)
        }
        .margins(.horizontal, 16)
        .margins(.vertical, 8)
    }

    func configure(with discoverPodcast: DiscoverPodcast, datetime: String?, onSubscribe: ((PodcastCellViewModel) -> Void)?) {
        configure(with: PodcastCellViewModel(discoverPodcast: discoverPodcast, datetime: datetime, onSubscribe: onSubscribe))
    }
}
