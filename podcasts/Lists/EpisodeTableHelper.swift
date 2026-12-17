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

    static func loadPlaylistEpisodes(tintColor: UIColor = AppTheme.appTintColor, query: String, interruptingWhen shouldInterrupt: @escaping () -> Bool) -> [ListEpisode]? {
        let loadedEpisodes = DataManager.shared.findPlaylistEpisodesWhere(query: query, arguments: nil, interruptingWhen: shouldInterrupt)
        return loadedEpisodes?.map { ListEpisode(episode: $0, tintColor: tintColor) }
    }

    static func loadSectionedEpisodes(tintColor: UIColor = AppTheme.appTintColor, query: String, arguments: [Any]?, episodeShortKey: (Episode) -> String) -> [ArraySection<String, ListEpisode>] {
        let loadedEpisodes = DataManager.shared.findEpisodesWhere(customWhere: query, arguments: arguments)

        var previousSectionName = ""
        var currSectionIndex = -1
        var newData = [ArraySection<String, ListEpisode>]()
        for episode in loadedEpisodes {
            let currSectionName = episodeShortKey(episode)

            if previousSectionName == currSectionName {
                var existingSection = newData[currSectionIndex]
                let listEpisode = ListEpisode(episode: episode, tintColor: tintColor)
                existingSection.elements.append(listEpisode)
                newData[currSectionIndex] = existingSection
            } else {
                let listEpisode = ListEpisode(episode: episode, tintColor: tintColor)
                newData.append(ArraySection(model: currSectionName, elements: [listEpisode]))
                currSectionIndex += 1
                previousSectionName = currSectionName
            }
        }

        return newData
    }

    static func loadSortedSectionedEpisodes(tintColor: UIColor = AppTheme.appTintColor, query: String, arguments: [Any]?, sectionComparator: (String, String) -> Bool, episodeShortKey: (Episode) -> String) -> [ArraySection<String, ListItem>] {
        let loadedEpisodes = DataManager.shared.findEpisodesWhere(customWhere: query, arguments: arguments)

        var sections = [String: [ListEpisode]]()
        for episode in loadedEpisodes {
            let sectionKey = episodeShortKey(episode)

            var section = sections[sectionKey] ?? [ListEpisode]()

            let listEpisode = ListEpisode(episode: episode, tintColor: tintColor)
            section.append(listEpisode)
            sections[sectionKey] = section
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

    static func searchSectionedEpisodes(for search: String, listenedTo: Bool, tintColor: UIColor = AppTheme.appTintColor, episodeShortKey: (Episode) -> String) -> [ArraySection<String, ListEpisode>] {
        let escapedSearch = search.escapeLike(escapeChar: "\\")
        let loadedEpisodes = DataManager.shared.findEpisodesAndPodcastsWhere(customWhere: escapedSearch, listenedTo: listenedTo)

        var previousSectionName = ""
        var currSectionIndex = -1
        var newData = [ArraySection<String, ListEpisode>]()
        for episode in loadedEpisodes {
            let currSectionName = episodeShortKey(episode)

            if previousSectionName == currSectionName {
                var existingSection = newData[currSectionIndex]
                let listEpisode = ListEpisode(episode: episode, tintColor: tintColor)
                existingSection.elements.append(listEpisode)
                newData[currSectionIndex] = existingSection
            } else {
                let listEpisode = ListEpisode(episode: episode, tintColor: tintColor)
                newData.append(ArraySection(model: currSectionName, elements: [listEpisode]))
                currSectionIndex += 1
                previousSectionName = currSectionName
            }
        }
        return newData
    }
}
