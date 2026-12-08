import Combine
import PocketCastsDataModel
import UIKit

/// Generates the title and passage for the bookmarks that are never shown the edit sheet:
/// the ones made with a headphone button, in CarPlay, or while the app is in the background
final class BookmarkEnrichmentObserver {
    static let shared = BookmarkEnrichmentObserver()

    private var cancellable: AnyCancellable?

    /// The edit sheet, where a bookmark is normally titled, only opens over the full screen player
    /// with the app in the foreground — see `BookmarksPlayerTabController`. A bookmark made from a
    /// transcript selection is the exception: the transcript opens the sheet itself, wherever it's
    /// shown from, so those are filtered out below rather than covered here.
    static var showsBookmarkEditSheet: Bool {
        UIApplication.shared.applicationState == .active
        && !CarPlayHelper.isConnectedToCarPlay
        && NavigationManager.shared.miniPlayer?.playerOpenState != .closed
    }

    /// Safe to call more than once
    func start(bookmarkManager: BookmarkManager = PlaybackManager.shared.bookmarkManager) {
        guard cancellable == nil else { return }

        cancellable = bookmarkManager.onBookmarkCreated
            .receive(on: RunLoop.main)
            .filter { !$0.isDuplicate && $0.source != .transcript && !Self.showsBookmarkEditSheet }
            .compactMap { event in
                bookmarkManager.bookmark(for: event.uuid).map { ($0, event.source) }
            }
            .sink { (bookmark: Bookmark, source: BookmarkAnalyticsSource) in
                Task {
                    await bookmarkManager.enrich(bookmark, source: source)
                }
            }
    }
}
