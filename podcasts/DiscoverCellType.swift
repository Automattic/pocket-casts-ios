import PocketCastsServer
import PocketCastsUtils
import UIKit

extension DiscoverItem {
    func cellType() -> DiscoverCellType? {
        switch (type, summaryStyle, expandedStyle) {
        case ("categories", "pills", _):
            return .categoriesSelector
        case ("podcast_list", "carousel", _):
            return .featuredSummary
        case ("podcast_list", "small_list", _):
            return .smallPagedListSummary
        case ("podcast_list", "large_list", _):
            return .largeListSummary
        case ("podcast_list", "single_podcast", _):
            return .singlePodcast
        case ("podcast_list", "collection", _):
            return .collectionSummary
        case ("categories", "category", _):
            return .categorySummary
        case ("episode_list", "single_episode", _):
            return .singleEpisode
        case ("episode_list", "collection", "plain_list"):
            return .collectionSummary
        case ("category_podcast_list", _, _):
            return .categoryPodcasts
        case ("podcast_list", "large_list_with_podcast", _):
            return .largeListWithPodcast
        case ("lists_list", "large_list", _):
            return .networksList
        case ("network_list", _, _):
            FileLog.shared.addMessage("Skipping legacy network_list Discover item") // Should never be used anymore
            return nil
        default:
            FileLog.shared.addMessage("Unknown Discover Item: \(type ?? "unknown") \(summaryStyle ?? "unknown")")
#if DEBUG
            UnknownDiscoverItemAlert.showIfNeeded(type: type, summaryStyle: summaryStyle, expandedStyle: expandedStyle)
#endif
            return nil
        }
    }
}

struct DiscoverCellModel: Hashable {
    let item: DiscoverItem
    let region: String
    let selectedCategory: DiscoverCategory?
}

enum DiscoverCellType: CaseIterable {
    case categoriesSelector
    case featuredSummary
    case smallPagedListSummary
    case largeListSummary
    case singlePodcast
    case collectionSummary
    case categorySummary
    case singleEpisode
    case categoryPodcasts
    case largeListWithPodcast
    case networksList

    struct ItemType: Hashable {
        let cellType: DiscoverCellType
        let model: DiscoverCellModel
    }

    func makeViewController(in region: String) -> (UIViewController & DiscoverSummaryProtocol) {
        switch self {
        case .categoriesSelector:
            CategoriesSelectorViewController()
        case .featuredSummary:
            FeaturedSummaryViewController()
        case .smallPagedListSummary:
            SmallPagedListSummaryViewController()
        case .largeListSummary:
            LargeListSummaryViewController()
        case .singlePodcast:
            SinglePodcastViewController()
        case .collectionSummary:
            HorizontalCollectionListViewController()
        case .categorySummary:
            CategorySummaryViewController(regionCode: region)
        case .singleEpisode:
            SingleEpisodeViewController()
        case .categoryPodcasts:
            CategoryPodcastsViewController(region: region)
        case .largeListWithPodcast:
            LargeListSummaryViewController()
        case .networksList:
            DiscoverNetworksListViewController()
        }
    }

    func createCellRegistration(parentViewController: UIViewController, delegate: DiscoverDelegate) -> UICollectionView.CellRegistration<UICollectionViewCell, ItemType> {
        return UICollectionView.CellRegistration<UICollectionViewCell, ItemType> { cell, _, item in

            let existingViewController = (cell.contentConfiguration as? UIViewControllerContentConfiguration)?.viewController as? (UIViewController & DiscoverSummaryProtocol)

            let vc = existingViewController ?? item.cellType.makeViewController(in: item.model.region)

            if existingViewController == nil {
                cell.contentConfiguration = UIViewControllerContentConfiguration(parentViewController: parentViewController, viewController: vc)
            }

            let opensPage = item.cellType == .categoriesSelector || item.cellType == .featuredSummary
            DiscoverSectionRule.update(in: cell, isVisible: Theme.shared.usesSerifText && !opensPage)

            vc.registerDiscoverDelegate(delegate)
            vc.populateFrom(item: item.model.item, region: item.model.region, category: item.model.selectedCategory)
        }
    }
}

/// The hairline Paper draws between Discover's sections
private final class DiscoverSectionRule: UIView {
    static func update(in cell: UICollectionViewCell, isVisible: Bool) {
        let existing = cell.subviews.compactMap { $0 as? DiscoverSectionRule }.first
        guard isVisible else {
            existing?.removeFromSuperview()
            return
        }

        let rule = existing ?? DiscoverSectionRule()
        rule.backgroundColor = ThemeColor.primaryUi05()
        if existing == nil {
            rule.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(rule)
            NSLayoutConstraint.activate([
                rule.topAnchor.constraint(equalTo: cell.topAnchor),
                rule.leadingAnchor.constraint(equalTo: cell.safeAreaLayoutGuide.leadingAnchor, constant: 16),
                rule.trailingAnchor.constraint(equalTo: cell.safeAreaLayoutGuide.trailingAnchor, constant: -16),
                rule.heightAnchor.constraint(equalToConstant: 1)
            ])
        }
        cell.bringSubviewToFront(rule)
    }
}
