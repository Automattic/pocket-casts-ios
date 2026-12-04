import Foundation
import PocketCastsServer

/// Backs the `lists_list` Discover row: a collection whose entries are podcast lists, one per network.
class DiscoverNetworksListModel: ObservableObject {
    @Published private(set) var networks: [NetworkListSummary] = []
    @Published private(set) var isLoading = false

    private(set) var item: DiscoverItem?
    private(set) var category: DiscoverCategory?

    private weak var delegate: DiscoverDelegate?

    /// The generation the list was built in, reported with every event about it.
    private var datetime: String?

    var serverHandler: DiscoverServerHandling = DiscoverServerHandler.shared

    var title: String {
        guard let title = item?.title?.localized else { return "" }

        return delegate?.replaceRegionName(string: title) ?? title
    }

    var showsShowAll: Bool {
        item?.expandedStyle != nil
    }

    /// The networks the row shows before "Show all", when the layout doesn't ask for a number.
    private let defaultVisibleNetworkCount = 10

    /// The networks the row shows, with the rest of them behind "Show all".
    var visibleNetworks: [NetworkListSummary] {
        Array(networks.prefix(max(0, item?.summaryItemCount ?? defaultVisibleNetworkCount)))
    }

    func registerDiscoverDelegate(_ delegate: DiscoverDelegate) {
        self.delegate = delegate
    }

    func populateFrom(item: DiscoverItem, region: String?, category: DiscoverCategory?, completion: (() -> Void)? = nil) {
        if item != self.item {
            networks = []
        }
        self.item = item
        self.category = category

        guard let source = delegate?.replaceRegionCode(string: item.source) ?? item.source else { return }

        isLoading = networks.isEmpty
        serverHandler.discoverPodcastCollection(source: source, authenticated: item.authenticated) { [weak self] collection in
            DispatchQueue.main.async { self?.isLoading = false }
            guard let networks = collection?.lists else { return }

            DispatchQueue.main.async {
                self?.datetime = collection?.datetime
                self?.networks = networks
                completion?()
            }
        }
    }

    func showAll() {
        guard delegate != nil, let item else { return }

        if let listId = item.uuid {
            AnalyticsHelper.listShowAllTapped(listId: listId, dateTime: datetime)
        } else {
            Analytics.track(.discoverShowAllTapped, properties: ["list_id": item.inferredListId])
        }

        showGrid()
    }

    /// Loads the networks and opens every one of them, as "Show all" does, for when they're asked
    /// for from outside the row, such as by a What's New message.
    func showAll(item: DiscoverItem) {
        populateFrom(item: item, region: nil, category: nil) {
            self.showGrid()
        }
    }

    /// Pushes the grid, which keeps the model alive for as long as it's on screen to open the
    /// network picked from it.
    private func showGrid() {
        guard let delegate, let item else { return }

        let gridController = DiscoverNetworksGridViewController(item: item, networks: networks) { network in
            self.show(network: network)
        }
        delegate.navController()?.pushViewController(gridController, animated: true)
    }

    func show(network: NetworkListSummary) {
        guard let delegate, let source = network.source else { return }

        serverHandler.discoverPodcastCollection(source: source, authenticated: item?.authenticated) { [weak self] collection in
            guard let self, let collection else { return }

            DispatchQueue.main.async {
                delegate.showExpanded(item: self.discoverItem(for: network), podcasts: collection.podcasts ?? [], podcastCollection: collection, datetime: collection.datetime)
            }
        }
    }

    /// The list the network points at, as the `DiscoverItem` the expanded screens expect.
    ///
    /// A network opens as a `network_grid`: ``ExpandedCollectionViewController`` and its header,
    /// laid out the way a curated collection is, titled the way a network is.
    private func discoverItem(for network: NetworkListSummary) -> DiscoverItem {
        DiscoverItem(
            id: network.uuid,
            uuid: network.uuid,
            title: network.title,
            type: network.type,
            summaryStyle: network.summaryStyle,
            expandedStyle: "network_grid",
            source: network.source,
            regions: item?.regions ?? []
        )
    }
}
