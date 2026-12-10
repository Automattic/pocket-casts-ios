import PocketCastsServer
import PocketCastsUtils
import UIKit

class FeaturedSummaryViewController: SimpleNotificationsViewController, GridLayoutDelegate, UICollectionViewDataSource, UICollectionViewDelegate, DiscoverSummaryProtocol, TinyPageControlDelegate {
    @IBOutlet var featuredCollectionView: ThemeableCollectionView!
    @IBOutlet var pageControl: TinyPageControl! {
        didSet {
            pageControl.delegate = self
        }
    }

    private var podcasts = [DiscoverPodcast]()
    private var sponsoredPodcasts = [DiscoverPodcast]()
    private var lists: [PodcastCollection] = []

    private static let cellId = "FeaturedCollectionViewCell"

    private var maxCellWidth = 400 as CGFloat
    private var cellHeight: CGFloat {
        return DiscoverFeaturedView.scaledHeight()
    }

    private var listType: String = ""
    private var lastLayedOutWidth = 0 as CGFloat
    private let maxFeaturedItems = 5

    private var listIdImpressionTracked: [String] = []

    private weak var delegate: DiscoverDelegate?
    private var category: DiscoverCategory?

    var serverHandler: DiscoverServerHandling = DiscoverServerHandler.shared
    @IBOutlet var featuredCollectionViewHeight: NSLayoutConstraint!
    @IBOutlet var dividerHeightConstraint: NSLayoutConstraint! {
        didSet {
            applyHairlineWidth(to: dividerHeightConstraint)
        }
    }

    private var horizontalSafeAreaInsets: UIEdgeInsets {
        UIEdgeInsets(top: 0, left: view.safeAreaInsets.left, bottom: 0, right: view.safeAreaInsets.right)
    }

    // MARK: - View Methods

    override func viewDidLoad() {
        super.viewDidLoad()

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: FeaturedSummaryViewController, _) in
            controller.updateSize()
        }

        (view as? ThemeableView)?.style = .primaryUi02

        featuredCollectionView.register(UINib(nibName: "FeaturedCollectionViewCell", bundle: nil), forCellWithReuseIdentifier: FeaturedSummaryViewController.cellId)
        featuredCollectionView.contentInsetAdjustmentBehavior = .never

        let gridLayout = featuredCollectionView.collectionViewLayout as! GridLayout

        gridLayout.delegate = self
        gridLayout.numberOfRowsOrColumns = 1
        gridLayout.scrollDirection = .horizontal

        maxCellWidth = view.bounds.width

        NotificationCenter.default.addObserver(self, selector: #selector(podcastStatusChanged), name: Constants.Notifications.podcastAdded, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(podcastStatusChanged), name: Constants.Notifications.podcastDeleted, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        if lastLayedOutWidth != view.bounds.width {
            lastLayedOutWidth = view.bounds.width
            maxCellWidth = view.bounds.width
            featuredCollectionViewHeight.constant = cellHeight
            featuredCollectionView.reloadData()

            updatePageCount()
            scroll(toPage: max(pageControl.currentPage, 0), animated: false)
        }
    }

    /// The safe area also changes vertically as the row scrolls under the bars, so the visible cells follow the horizontal insets without a reload.
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()

        for case let cell as FeaturedCollectionViewCell in featuredCollectionView.visibleCells {
            cell.featuredView.contentInsets = horizontalSafeAreaInsets
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        featuredCollectionView.reloadData()
        featuredCollectionView.initializeAutoScrollTimer()
    }

    override func viewDidDisappear(_ animated: Bool) {
        featuredCollectionView.stopAutoScrollTimer()
    }

    @objc private func podcastStatusChanged(notificiation: Notification) {
        guard let object = notificiation.object else { return }
        let uuid = object as! String
        if let index = podcasts.firstIndex(where: { $0.uuid == uuid }) {
            featuredCollectionView.reloadItems(at: [IndexPath(row: index, section: 0)])
        }
    }

    // MARK: - GridLayoutDelegate

    func scaleForItem(inCollectionView collectionView: UICollectionView, withLayout layout: UICollectionViewLayout, atIndexPath indexPath: IndexPath) -> UInt {
        2
    }

    func sizeForItem(inCollectionView collectionView: UICollectionView, withLayout layout: UICollectionViewLayout, atIndexPath indexPath: IndexPath) -> CGSize {
        CGSize(width: maxCellWidth, height: cellHeight)
    }

    // MARK: - UICollectionView Methods

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: FeaturedSummaryViewController.cellId, for: indexPath) as! FeaturedCollectionViewCell

        cell.featuredView.contentInsets = horizontalSafeAreaInsets

        let podcast = podcasts[indexPath.row]
        if let delegate {
            cell.populateFrom(podcast, isSubscribed: delegate.isSubscribed(podcast: podcast), listName: listType, isSponsored: sponsoredPodcasts.contains(podcast))
            cell.featuredView.onSubscribe = { [weak self] in
                if let listId = self?.listId(for: podcast), let podcastUuid = podcast.uuid {
                    AnalyticsHelper.podcastSubscribedFromList(listId: listId, podcastUuid: podcastUuid)
                }
                delegate.subscribe(podcast: podcast)
            }
        }

        if let uuid = podcast.uuid {
            ColorManager.darkThemeTintColor(forPodcastUuid: uuid, completion: { (color: UIColor) in
                DispatchQueue.main.async {
                    cell.setPodcastColor(color)
                }
            })
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let delegate else { return }

        let podcast = podcasts[indexPath.row]
        let listId = listId(for: podcast)
        delegate.show(discoverPodcast: podcast, placeholderImage: nil, isFeatured: true, listUuid: listId)

        if let listId, let podcastUuid = podcast.uuid {
            AnalyticsHelper.podcastTappedFromList(listId: listId, podcastUuid: podcastUuid)
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        podcasts.count
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        guard let podcast = podcasts[safe: indexPath.row],
              let listId = listId(for: podcast),
              !listIdImpressionTracked.contains(listId) else {
            return
        }

        let categoryId = category?.id.map(String.init)
        AnalyticsHelper.listImpression(listId: listId, category: categoryId)
        listIdImpressionTracked.append(listId)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateCurrentPage()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        featuredCollectionView.initializeAutoScrollTimer()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        featuredCollectionView.stopAutoScrollTimer()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        AppTheme.defaultStatusBarStyle()
    }

    // MARK: - DiscoverSummaryProtocol

    func populateFrom(item: DiscoverItem, region: String?, category: DiscoverCategory?) {
        guard let source = item.source, let title = item.title?.localized else { return }

        if let delegate {
            listType = delegate.replaceRegionName(string: title)
        }

        self.category = category

        let dispatchGroup = DispatchGroup()

        var podcastsToShow: [DiscoverPodcast] = []

        var sponsoredPodcastsToAdd: [Int: DiscoverPodcast] = [:]

        dispatchGroup.enter()
        serverHandler.discoverPodcastList(source: source, authenticated: item.authenticated, completion: { podcastList in
            guard let discoverPodcast = podcastList?.podcasts else { return }

            podcastsToShow = discoverPodcast

            dispatchGroup.leave()
        })

        if let sponsoredPodcasts = item.sponsoredPodcasts {
            for sponsored in sponsoredPodcasts {
                if let source = sponsored.source, let position = sponsored.position {
                    dispatchGroup.enter()
                    serverHandler.discoverPodcastCollection(source: source, authenticated: item.authenticated, completion: { [weak self] podcastList in
                        guard let podcastList, let discoverPodcast = podcastList.podcasts?.first else { return }

                        sponsoredPodcastsToAdd[position] = discoverPodcast

                        self?.lists.append(podcastList)

                        dispatchGroup.leave()
                    })
                }
            }
        }

        dispatchGroup.notify(queue: DispatchQueue.main) { [weak self] in
            guard let self else {
                return
            }

            // Add featured podcasts
            self.podcasts = Array(podcastsToShow.prefix(self.maxFeaturedItems))

            // Add sponsored podcasts - note that these must be ordered to end up at the proper positions
            for sponsoredPodcastToAdd in sponsoredPodcastsToAdd.sorted(by: { $0.key < $1.key }) {
                self.podcasts.insert(sponsoredPodcastToAdd.value, safelyAt: sponsoredPodcastToAdd.key)
            }
            self.sponsoredPodcasts = sponsoredPodcastsToAdd.map { $0.value }

            // Update and reload
            self.updatePageCount()
            self.featuredCollectionView.reloadData()
            self.featuredCollectionView.scrollToLeadingEdge()
        }
    }

    func registerDiscoverDelegate(_ delegate: DiscoverDelegate) {
        self.delegate = delegate
    }

    // MARK: - TinyPageControl delegate

    func pageDidChange(_ newPage: Int) {
        scroll(toPage: newPage, animated: true)
    }

    private func scroll(toPage newPage: Int, animated: Bool) {
        featuredCollectionView.layoutIfNeeded()
        let offset = CGFloat(newPage) * featuredCollectionView.bounds.width
        featuredCollectionView.setContentOffset(CGPoint(x: featuredCollectionView.leadingAlignedOffsetX(offset), y: 0), animated: animated)
    }

    private func updatePageCount() {
        let numberOfPages = maxFeaturedItems < podcasts.count ? podcasts.count : maxFeaturedItems
        if numberOfPages == 0 { return }

        pageControl.numberOfPages = numberOfPages
        updateCurrentPage()
    }

    private func updateCurrentPage() {
        guard featuredCollectionView.frame.width != .zero else { return }
        let currentPage = Int(round(featuredCollectionView.leadingAlignedOffsetX(featuredCollectionView.contentOffset.x) / featuredCollectionView.frame.width))

        if currentPage == pageControl.currentPage { return }
        pageControl.currentPage = currentPage

        Analytics.track(.discoverFeaturedPageChanged, properties: ["current_page": currentPage + 1, "total_pages": pageControl.numberOfPages])
    }

    // MARK: - Sponsored Podcast methods

    func listId(for podcast: DiscoverPodcast) -> String? {
        lists.first(where: { $0.podcasts?.contains(podcast) ?? false })?.listId
    }

    // MARK: - Dynamic Type support

    func updateSize() {
        lastLayedOutWidth = 0
        featuredCollectionViewHeight.constant = cellHeight
    }
}

#if DEBUG

import SwiftUI

#Preview("Featured carousel") {
    let section = FeaturedSummaryViewController()
    section.serverHandler = PreviewDiscoverServerHandler(
        podcastList: DiscoverPreviewData.podcastList(title: "Featured", podcasts: DiscoverPreviewData.podcasts(5))
    )
    return DiscoverSectionPreview(
        section: section,
        item: DiscoverPreviewData.item(.featuredSummary, title: "Featured")
    )
}

#Preview("Featured carousel · sponsored slot") {
    let sponsoredSource = "https://lists.pocketcasts.com/preview-sponsored.json"
    let section = FeaturedSummaryViewController()
    section.serverHandler = PreviewDiscoverServerHandler(
        podcastList: DiscoverPreviewData.podcastList(title: "Featured", podcasts: DiscoverPreviewData.podcasts(5)),
        collectionsBySource: [
            sponsoredSource: DiscoverPreviewData.podcastCollection(
                title: "Paid placement",
                podcasts: [DiscoverPreviewData.podcast(at: 9)]
            )
        ]
    )
    return DiscoverSectionPreview(
        section: section,
        item: DiscoverPreviewData.item(
            .featuredSummary,
            title: "Featured",
            sponsoredPodcasts: [DiscoverPreviewData.sponsoredPodcast(position: 1, source: sponsoredSource)]
        )
    )
}

#endif
