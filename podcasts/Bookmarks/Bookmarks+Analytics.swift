import Foundation

// MARK: - Source

enum BookmarkAnalyticsSource: String, AnalyticsDescribable {
    case profile = "profile_screen"
    case podcasts = "podcast_screen"
    case episodes = "episode_details"
    case player
    case miniPlayer = "mini_player"
    case files
    case headphones
    case carPlay = "carplay"
    case whatsNew = "whats_new"

    /// Created from a passage the user selected in the transcript
    case transcript

    case unknown

    var analyticsDescription: String {
        rawValue
    }
}

// MARK: - Smart Bookmarks

/// Which of the two paths generated a bookmark's title and passage.
///
/// Bookmarks made with a headphone button, in CarPlay, or with the app backgrounded never
/// open the edit sheet, so the two paths have to be measurable apart.
enum BookmarkEnrichmentTrigger: String, AnalyticsDescribable {
    case editSheet = "edit_sheet"
    case background

    var analyticsDescription: String { rawValue }
}

extension BookmarkSortOption: AnalyticsDescribable {
    var analyticsDescription: String {
        switch self {
        case .newestToOldest:
            return "date_added_newest_to_oldest"
        case .oldestToNewest:
            return "date_added_oldest_to_newest"
        case .timestamp:
            return "timestamp"
        case .episode:
            return "episode"
        case .podcastAndEpisode:
            return "podcastAndEpisode"
        }
    }
}

extension HeadphoneControlAction: AnalyticsDescribable {
    var analyticsDescription: String {
        switch self {
        case .skipBack:
            return "skip_back"
        case .skipForward:
            return "skip_forward"
        case .previousChapter:
            return "previous_chapter"
        case .nextChapter:
            return "next_chapter"
        case .addBookmark:
            return "add_bookmark"
        }
    }
}
