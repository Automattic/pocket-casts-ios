import DifferenceKit
import Foundation
import PocketCastsDataModel
import UIKit

struct EpisodeTableHelper {
    static func loadEpisodes(tintColor: UIColor = AppTheme.appTintColor, query: String, arguments: [Any]?) -> [ListEpisode] {
        let loadedEpisodes = DataManager.shared.findEpisodesWhere(customWhere: query, arguments: arguments)
        return loadedEpisodes.map { ListEpisode(episode: $0, tintColor: tintColor) }
    }

    static func loadPlaylistEpisodes(tintColor: UIColor = AppTheme.appTintColor, query: String, arguments: [Any]? = nil) -> [ListEpisode] {
        let loadedEpisodes = DataManager.shared.findPlaylistEpisodesWhere(query: query, arguments: arguments)
        return loadedEpisodes.map { ListEpisode(episode: $0, tintColor: tintColor) }
    }

    static func loadSectionedEpisodes(tintColor: UIColor = AppTheme.appTintColor, query: String, arguments: [Any]?, episodeShortKey: (Episode) -> String) -> [ArraySection<String, ListEpisode>] {
        let loadedEpisodes = DataManager.shared.findEpisodesWhere(customWhere: query, arguments: arguments)
        return sectionedEpisodes(loadedEpisodes, tintColor: tintColor, episodeShortKey: episodeShortKey)
    }

    static func searchSectionedEpisodes(for search: String, listenedTo: Bool, tintColor: UIColor = AppTheme.appTintColor, episodeShortKey: (Episode) -> String) -> [ArraySection<String, ListEpisode>] {
        let escapedSearch = search.escapeLike(escapeChar: "\\")
        let loadedEpisodes = DataManager.shared.findEpisodesAndPodcastsWhere(customWhere: escapedSearch, listenedTo: listenedTo)
        return sectionedEpisodes(loadedEpisodes, tintColor: tintColor, episodeShortKey: episodeShortKey)
    }

    private static func sectionedEpisodes(_ episodes: [Episode], tintColor: UIColor, episodeShortKey: (Episode) -> String) -> [ArraySection<String, ListEpisode>] {
        var sections = [ArraySection<String, ListEpisode>]()
        for episode in episodes {
            let key = episodeShortKey(episode)
            let item = ListEpisode(episode: episode, tintColor: tintColor)
            if let last = sections.indices.last, sections[last].model == key {
                sections[last].elements.append(item)
            } else {
                sections.append(ArraySection(model: key, elements: [item]))
            }
        }

        return sections
    }

    static func loadSortedSectionedEpisodes(tintColor: UIColor = AppTheme.appTintColor, query: String, arguments: [Any]?, sectionComparator: (String, String) -> Bool, episodeShortKey: (Episode) -> String) -> [ArraySection<String, ListItem>] {
        let loadedEpisodes = DataManager.shared.findEpisodesWhere(customWhere: query, arguments: arguments)

        var sections = [String: [ListEpisode]]()
        for episode in loadedEpisodes {
            let sectionKey = episodeShortKey(episode)
            sections[sectionKey, default: []].append(ListEpisode(episode: episode, tintColor: tintColor))
        }

        let sortedSections = sections.sorted { section1, section2 -> Bool in
            sectionComparator(section1.key, section2.key)
        }

        var newData = ArraySection<String, ListItem>(model: "episodes", elements: [])
        for section in sortedSections {
            newData.elements.append(ListHeader(headerTitle: section.key, isSectionHeader: false, sectionNumber: Int(section.value.first?.episode.seasonNumber ?? -1)))
            newData.elements.append(contentsOf: section.value)
        }

        return [newData]
    }
}
