import SwiftUI

// MARK: - PlayerActionBarStyle

/// A style that should be used if the action bar appears in the full screen player
struct PlayerActionBarStyle: ActionBarStyle {
    @ObservedObject private var theme: Theme = .shared

    var backgroundTint: Color {
        theme.playerBackground02
    }

    var buttonColor: Color {
        theme.playerBackground01
    }

    var titleColor: Color {
        theme.playerContrast01
    }

    var iconColor: Color {
        theme.playerContrast01
    }
}

// MARK: - ThemedActionBarStyle

/// A style that should be used if the action bar appears in the full screen player
struct ThemedActionBarStyle: ActionBarStyle {
    @ObservedObject private var theme: Theme = .shared

    var backgroundTint: Color {
        theme.primaryUi01
    }

    var buttonColor: Color {
        theme.primaryInteractive01
    }

    var titleColor: Color {
        theme.primaryText01
    }

    var iconColor: Color {
        theme.primaryInteractive02
    }
}
