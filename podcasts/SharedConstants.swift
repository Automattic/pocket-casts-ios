import Foundation

enum SharedConstants {
    enum GroupUserDefaults {
        public static let groupContainerId = "group.au.com.shiftyjelly.pocketcasts"
        public static let upNextItems = "upNextItems"
        public static let upNextItemsCount = "upNextItemsCount"
        public static let siriSearchItems = "siriSearchItems"
        public static let topFilterName = "topFilterTitle"
        public static let topFilterItems = "topFilterItems"
        public static let isPlaying = "isPlaying"
        public static let appIcon = "appIcon"
        public static let tintWidgetArtwork = "tintWidgetArtwork"

        public static var defaults: UserDefaults {
            UserDefaults(suiteName: groupContainerId) ?? .standard
        }
    }

    enum PlaybackEffects {
        public static let maximumPlaybackSpeed = 3.0
        public static let minimumPlaybackSpeed = 0.5
        public static let maximumHlsPlaybackSpeed = 2.0
    }
}
