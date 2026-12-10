import Foundation
import PocketCastsServer
import PocketCastsUtils
import Combine
import SwiftUI
import UIKit

extension ThemeType {
    static var displayOrder: [ThemeType] {
        let themes: [ThemeType] = [.light, .dark, .rosé, .extraDark, .indigo, .contrastDark, .contrastLight, .electric, .classic]
        return FeatureFlag.paperTheme.enabled ? themes + [.paper] : themes
    }

    /// The theme to use for a saved value, which may be Paper when it's no longer offered.
    init(saved: Old) {
        let theme = ThemeType(old: saved)
        self = theme == .paper && !FeatureFlag.paperTheme.enabled ? .light : theme
    }

    var isDark: Bool {
        switch self {
        case .dark, .extraDark, .electric, .contrastDark:
            return true
        case .light, .classic, .indigo, .rosé, .contrastLight, .paper:
            return false
        }
    }

    var isPlusOnly: Bool {
        switch self {
        case .electric, .classic, .paper:
            return true
        default:
            return false
        }
    }

    var description: String {
        switch self {
        case .light:
            return L10n.themeLight
        case .dark:
            return L10n.themeDark
        case .extraDark:
            return L10n.themeExtraDark
        case .electric:
            return L10n.themeElectricity
        case .classic:
            return L10n.themeClassic
        case .indigo:
            return L10n.themeIndigo
        case .rosé:
            return L10n.themeRose
        case .contrastLight:
            return L10n.themeLightContrast
        case .contrastDark:
            return L10n.themeDarkContrast
        case .paper:
            return L10n.themePaper
        }
    }

    var icon: UIImage? {
        UIImage(named: imageName)
    }

    var imageName: String {
        switch self {
        case .light:
            return"lightThemeAbstract"
        case .dark:
            return "darkThemeAbstract"
        case .extraDark:
            return "extraDarkThemeAbstract"
        case .electric:
            return "electricityThemeAbstract"
        case .classic:
            return "classicThemeAbstract"
        case .indigo:
            return "indigoThemeAbstract"
        case .rosé:
            return "roseThemeAbstract"
        case .contrastLight:
            return "contrastLightThemeAbstract"
        case .contrastDark:
            return "contrastDarkThemeAbstract"
        // Paper draws its own thumbnail
        case .paper:
            return "lightThemeAbstract"
        }
    }
}

class Theme: ObservableObject {
    static let themeKey = "theme"
    static let preferredDarkThemeKey = "preferredDarkTheme"
    static let preferredLightThemeKey = "preferredLightTheme"
    static let shared = Theme()

    typealias ThemeType = PocketCastsServer.ThemeType

    /// Paper sets headlines and reading text in a serif, like a printed page
    var usesSerifText: Bool { activeTheme == .paper }

    var headlineFontDesign: UIFontDescriptor.SystemDesign { usesSerifText ? .serif : .default }

    /// Rosé rounds its large titles and softens the corners of artwork
    var usesSoftStyle: Bool { activeTheme == .rosé && FeatureFlag.roseSoftStyle.enabled }

    /// The design of the large titles, which Rosé changes on top of the headlines Paper does
    var titleFontDesign: UIFontDescriptor.SystemDesign { usesSoftStyle ? .serif : headlineFontDesign }

    /// `titleFontDesign` for SwiftUI
    var titleDesign: Font.Design? { usesSoftStyle || usesSerifText ? .serif : nil }

    func artworkCornerRadius(_ radius: CGFloat) -> CGFloat { usesSoftStyle ? radius * 3.5 : radius }

    private static let customAccentKey = "customAccentColor"

    /// The picked accent as it's shown on light and on dark themes, cached because every theme color reads it
    private static var customAccents = loadCustomAccents()

    private static func loadCustomAccents() -> (onLight: UIColor, onDark: UIColor)? {
        guard FeatureFlag.customAccentColor.enabled, let hex = UserDefaults.standard.string(forKey: customAccentKey) else { return nil }

        let color = UIColor(hex: hex)
        return (color.legible(on: .white), color.legible(on: UIColor(hex: "#292B2E")))
    }

    /// The color picked in place of the theme's accent
    static var customAccentColor: UIColor? {
        get { UserDefaults.standard.string(forKey: customAccentKey).map { UIColor(hex: $0) } }
        set {
            UserDefaults.standard.set(newValue?.hexString(), forKey: customAccentKey)
            customAccents = loadCustomAccents()
            shared.objectWillChange.send()
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.themeChanged)
        }
    }

    static func customAccent(for theme: ThemeType) -> UIColor? {
        guard let customAccents else { return nil }
        return theme.isDark ? customAccents.onDark : customAccents.onLight
    }

    #if !os(tvOS)
    /// The font of navigation bar titles, for the themes that don't use the system's
    var navigationTitleFont: UIFont? {
        if usesSerifText || usesSoftStyle {
            return UIFont.systemFont(ofSize: 19, weight: .bold).withDesign(.serif)
        }
        return UIFont.pocketCasts(ofSize: 17, weight: .semibold)
    }
    #endif

    /// Paper's player is a light page, while every other theme's player is dark
    static var usesLightPlayer: Bool { shared.activeTheme == .paper }

    /// The theme for the player controls that otherwise take the dark colors
    static var playerThemeOverride: ThemeType { usesLightPlayer ? .paper : .dark }

    static var playerForegroundColor: UIColor { usesLightPlayer ? ThemeColor.playerContrast01(for: .paper) : .white }

    #if !os(tvOS)
    static var playerStatusBarStyle: UIStatusBarStyle { usesLightPlayer ? .darkContent : .lightContent }
    #endif

    private static let classicPocketCastsFontKey = "classicPocketCastsFont"

    /// Whether the Classic theme is set in the Pocket Casts typeface
    static var classicUsesPocketCastsFont: Bool {
        get { UserDefaults.standard.object(forKey: classicPocketCastsFontKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: classicPocketCastsFontKey)
            shared.updateTypeface()
            shared.objectWillChange.send()
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.themeChanged)
        }
    }

    private func updateTypeface() {
        #if !os(tvOS)
        UIFont.serifFace = usesSoftStyle ? "Didot-Bold" : nil
        UIFont.usesPocketCastsFont = FeatureFlag.pocketCastsFont.enabled && activeTheme == .classic && Theme.classicUsesPocketCastsFont
        #endif
    }

    private static let focusThemeKey = "focusTheme"

    /// The theme a Focus filter asks for, which wins over the user's own while that Focus is on
    static var focusTheme: ThemeType? {
        get {
            guard FeatureFlag.focusThemes.enabled,
                  let saved = UserDefaults.standard.object(forKey: focusThemeKey) as? Int,
                  let old = ThemeType.Old(rawValue: saved) else { return nil }

            let theme = ThemeType(saved: old)
            return theme.isPlusOnly && !SubscriptionHelper.hasActiveSubscription() ? nil : theme
        }
        set {
            guard UserDefaults.standard.object(forKey: focusThemeKey) as? Int != newValue?.old.rawValue else { return }

            UserDefaults.standard.set(newValue?.old.rawValue, forKey: focusThemeKey)
            shared.toggleTheme()
        }
    }

    private static let paperBlackAndWhiteArtworkKey = "paperBlackAndWhiteArtwork"

    /// Whether the Paper theme prints artwork in black and white, which is opt-in
    static var paperBlackAndWhiteArtwork: Bool {
        get { UserDefaults.standard.bool(forKey: paperBlackAndWhiteArtworkKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: paperBlackAndWhiteArtworkKey)
            shared.objectWillChange.send()
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.podcastImageReCacheRequired)
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.themeChanged)
        }
    }

    @Published var activeTheme: ThemeType {
        willSet {
            // There's a SwiftUI bug (last checked in SwiftUI 3, iOS 15.4) where if this variable changes while the app is backgrounded, the events aren't correctly sent so here we manually fire a will change if our app isn't active
            // before removing this, test for the bug in this issue: https://github.com/shiftyjelly/pocketcasts-ios/issues/3969
            if UIApplication.shared.applicationState != .active {
                objectWillChange.send()
            }
        }
        didSet {
            UserDefaults.standard.set(activeTheme.old.rawValue, forKey: Theme.themeKey)
            updateTypeface()

            // if the user is changing from or to the radioactive theme, we need to clear our memory cache because processing is applied to these images
            NotificationCenter.postOnMainThread(notification: Constants.Notifications.podcastImageReCacheRequired)

            NotificationCenter.postOnMainThread(notification: Constants.Notifications.themeChanged)
        }
    }

    init() {
        let savedTheme = UserDefaults.standard.integer(forKey: Theme.themeKey)
        if savedTheme == 0 && UserDefaults.standard.object(forKey: Constants.UserDefaults.shouldFollowSystemThemeKey) == nil {
            Settings.shouldFollowSystemTheme = true
        }
        activeTheme = ThemeType(saved: ThemeType.Old(rawValue: savedTheme) ?? .light)
        updateTypeface()

        NotificationCenter.default.addObserver(self, selector: #selector(systemThemeDidChange(_:)), name: Constants.Notifications.systemThemeMayHaveChanged, object: nil)
    }

    init(previewTheme: ThemeType) {
        activeTheme = previewTheme
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func systemThemeDidChange(_ notification: Notification) {
        if Settings.shouldFollowSystemTheme {
            toggleTheme()
        }
    }

    static var isDarkTheme: Bool {
        Theme.shared.activeTheme.isDark
    }

    class func preferredDarkTheme() -> ThemeType {
        let savedType = UserDefaults.standard.integer(forKey: preferredDarkThemeKey)

        guard let oldTheme = ThemeType.Old(rawValue: savedType) else { return .dark }

        let themeType = ThemeType(saved: oldTheme)

        return themeType
    }

    class func setPreferredDarkTheme(_ preferredType: ThemeType, systemIsDark: Bool, userInitiated: Bool = false) {
        UserDefaults.standard.setValue(preferredType.old.rawValue, forKey: preferredDarkThemeKey)

        // change the active theme if it needs to change
        if Settings.shouldFollowSystemTheme, systemIsDark {
            Theme.shared.activeTheme = preferredType
        }

        guard userInitiated else { return }
        Settings.trackValueChanged(.settingsAppearanceDarkThemeChanged, value: preferredType)
    }

    class func preferredLightTheme() -> ThemeType {
        let savedType = UserDefaults.standard.integer(forKey: preferredLightThemeKey)

        guard let oldTheme = ThemeType.Old(rawValue: savedType) else { return .light }

        let themeType = ThemeType(saved: oldTheme)

        return themeType
    }

    class func setPreferredLightTheme(_ preferredType: ThemeType, systemIsDark: Bool) {
        UserDefaults.standard.setValue(preferredType.old.rawValue, forKey: preferredLightThemeKey)

        // change the active theme if it needs to change
        if Settings.shouldFollowSystemTheme {
            if !systemIsDark {
                Theme.shared.activeTheme = preferredType
            }
            Settings.trackValueChanged(.settingsAppearanceLightThemeChanged, value: preferredType)
        } else {
            Theme.shared.activeTheme = preferredType
            Settings.trackValueChanged(.settingsAppearanceThemeChanged, value: preferredType)
        }
    }

    func toggleTheme() {
        let newTheme = toggledThemed()
        if activeTheme != newTheme {
            activeTheme = toggledThemed()
        }
    }

    private func toggledThemed() -> ThemeType {
        if let focusTheme = Theme.focusTheme { return focusTheme }

        guard Settings.shouldFollowSystemTheme else {
            return Theme.preferredLightTheme()
        }

        return Theme.systemIsDark ? Theme.preferredDarkTheme() : Theme.preferredLightTheme()
    }
}

private extension UIColor {
    /// The color, shaded until text in it can be read on the background
    func legible(on background: UIColor) -> UIColor {
        let isLightBackground = background.luminance > 0.5
        var color = self
        for step in 1...20 {
            let lighter = max(color.luminance, background.luminance) + 0.05
            let darker = min(color.luminance, background.luminance) + 0.05
            if lighter / darker >= 4.5 { break }

            color = blended(toward: isLightBackground ? 0 : 1, amount: CGFloat(step) / 20)
        }
        return color
    }

    private func blended(toward target: CGFloat, amount: CGFloat) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return UIColor(red: red + (target - red) * amount, green: green + (target - green) * amount, blue: blue + (target - blue) * amount, alpha: alpha)
    }

    private var luminance: CGFloat {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let linear = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}
