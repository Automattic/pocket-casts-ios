import PocketCastsDataModel
import SwiftUI

// MARK: - Theme

class BookmarkEditTheme: ThemeObserver {
    enum Style {
        case player
        case themed
    }

    let episode: BaseEpisode?
    let style: Style

    init(episode: BaseEpisode?, style: Style = .player) {
        self.episode = episode
        self.style = style
    }

    var background: Color {
        switch style {
        case .player: PlayerColorHelper.playerBackgroundColor01(for: theme.activeTheme, episode: episode).color
        case .themed: theme.primaryUi01
        }
    }

    var title: Color {
        switch style {
        case .player: theme.playerContrast01
        case .themed: theme.primaryText01
        }
    }

    var subTitle: Color {
        switch style {
        case .player: theme.playerContrast02
        case .themed: theme.primaryText02
        }
    }

    var closeButton: Color {
        switch style {
        case .player: theme.playerContrast01
        case .themed: theme.primaryText01
        }
    }

    var textField: Color {
        switch style {
        case .player: theme.playerContrast01
        case .themed: theme.primaryText01
        }
    }

    var textFieldAccent: Color {
        switch style {
        case .player: PlayerColorHelper.playerHighlightColor01(for: .dark, episode: episode).color
        case .themed: theme.primaryInteractive01
        }
    }

    var textFieldPlaceholder: Color {
        switch style {
        case .player: theme.playerContrast05
        case .themed: theme.primaryText02
        }
    }

    var textFieldUnderline: Color {
        switch style {
        case .player: theme.playerContrast05
        case .themed: theme.primaryUi05
        }
    }

    var saveButton: Color {
        switch style {
        case .player: saveButtonBackground.luminance() < 0.5 ? .white : .black
        case .themed: theme.primaryInteractive02
        }
    }

    var saveButtonBackground: Color {
        switch style {
        case .player: PlayerColorHelper.playerHighlightColor01(for: .dark, episode: episode).color
        case .themed: theme.primaryInteractive01
        }
    }
}
