import Foundation
import PocketCastsDataModel
import PocketCastsUtils
import SwiftUI
import UIKit

struct PlayerColorHelper {
    static func playerBackgroundColor01(for theme: Theme.ThemeType = Theme.shared.activeTheme,
                                        episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastBackgroundColor = backgroundColor(for: episode) else { return UIColor.black }

        return ThemeColor.playerBackground01(podcastColor: podcastBackgroundColor, for: theme)
    }

    static func playerBackgroundColor02(for theme: Theme.ThemeType = Theme.shared.activeTheme,
                                        episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastBackgroundColor = backgroundColor(for: episode) else { return UIColor.black }

        return ThemeColor.playerBackground02(podcastColor: podcastBackgroundColor, for: theme)
    }

    static var sheetBackgroundColor: UIColor {
        LiquidGlass.isEnabled ? AppTheme.optionPickerBackgroundColor(for: .dark).withAlphaComponent(0.85) : playerBackgroundColor01()
    }

    static var sheetContentBackgroundColor: UIColor {
        LiquidGlass.isEnabled ? .clear : playerBackgroundColor01()
    }

    static var sheetHeaderColor: UIColor {
        LiquidGlass.isEnabled ? .clear : playerBackgroundColor02()
    }

    static func playerHighlightColor01(for theme: Theme.ThemeType = Theme.shared.activeTheme,
                                       episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastColor = tint(for: episode, with: theme) else { return UIColor.white }

        return ThemeColor.playerHighlight01(podcastColor: theme.isDark ? readableOnDarkBackground(podcastColor) : podcastColor)
    }

    static func playerHighlightColor02(for theme: Theme.ThemeType = Theme.shared.activeTheme,
                                       episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastColor = tint(for: episode, with: theme) else { return UIColor.white }

        return ThemeColor.playerHighlight02(podcastColor: podcastColor)
    }

    static func playerHighlightColor06(for theme: Theme.ThemeType,
                                       episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastColor = tint(for: episode, with: theme) else { return UIColor.white }

        return ThemeColor.playerHighlight06(podcastColor: podcastColor)
    }

    static func playerHighlightColor07(for theme: Theme.ThemeType,
                                       episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastColor = tint(for: episode, with: theme) else { return UIColor.white }

        return ThemeColor.playerHighlight07(podcastColor: podcastColor)
    }

    static func podcastInteractive03(for theme: Theme.ThemeType,
                                     episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastColor = tint(for: episode, with: theme) else { return UIColor.white }

        return ThemeColor.podcastInteractive03(podcastColor: podcastColor)
    }

    static func podcastInteractive04(for theme: Theme.ThemeType,
                                     episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastColor = tint(for: episode, with: theme) else { return UIColor.white }

        return ThemeColor.podcastInteractive04(podcastColor: podcastColor)
    }

    static func podcastInteractive05(for theme: Theme.ThemeType,
                                     episode: BaseEpisode? = PlaybackManager.shared.currentEpisode) -> UIColor {
        guard let podcastColor = tint(for: episode, with: theme) else { return UIColor.white }

        return ThemeColor.podcastInteractive05(podcastColor: podcastColor)
    }

    private static func readableOnDarkBackground(_ color: UIColor) -> UIColor {
        let background = Color(hex: "#404040")
        var result = color
        for whiteAmount in stride(from: 0.05, through: 1, by: 0.05) {
            if Color(uiColor: result).contrast(with: background) >= 4.5 { break }
            result = UIColor.calculateColor(orgColor: color, overlayColor: UIColor.white.withAlphaComponent(whiteAmount))
        }
        return result
    }

    private static func tint(for episode: BaseEpisode?, with theme: Theme.ThemeType) -> UIColor? {
        if let userEpisode = episode as? UserEpisode {
            return userEpisode.imageColor > 0 ? AppTheme.userEpisodeColor(number: Int(userEpisode.imageColor)) : AppTheme.userEpisodeNoArtworkColor
        }

        guard let parentPodcast = (episode as? Episode)?.parentPodcast() else {
            return nil
        }

        return theme.isDark ? ColorManager.darkThemeTint(for: parentPodcast) : ColorManager.lightThemeTint(for: parentPodcast)
    }

    static func backgroundColor(for episode: BaseEpisode?) -> UIColor? {
        guard let parentPodcast = (episode as? Episode)?.parentPodcast() else {
            return nil
        }

        return ColorManager.backgroundColor(for: parentPodcast)
    }
}

extension UIView {
    func applySystemSeparatorStyle() {
        guard LiquidGlass.isEnabled else { return }
        backgroundColor = .separator
        constraints.first { $0.firstAttribute == .height }?.constant = 1 / max(traitCollection.displayScale, 2)
    }
}
