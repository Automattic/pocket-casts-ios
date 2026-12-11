#if DEBUG
import AppIntents

/// Lets a Focus, set up in iOS Settings, pick the theme the app wears while it's on.
/// Debug builds only, like the `focusThemes` flag, so release builds don't list it in Settings.
struct ThemeFocusFilter: SetFocusFilterIntent {
    static var title = LocalizedStringResource("focus_filter_theme_title", defaultValue: "Set theme", table: "AppIntents")
    static var description = IntentDescription(
        LocalizedStringResource("focus_filter_theme_description", defaultValue: "Choose the theme Pocket Casts uses while this Focus is on.", table: "AppIntents")
    )

    @Parameter(title: LocalizedStringResource("focus_filter_theme_parameter", defaultValue: "Theme", table: "AppIntents"))
    var theme: FocusTheme?

    var displayRepresentation: DisplayRepresentation {
        guard let theme, let name = FocusTheme.caseDisplayRepresentations[theme] else {
            return DisplayRepresentation(title: Self.title)
        }
        return DisplayRepresentation(title: Self.title, subtitle: name.title)
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        Theme.focusTheme = theme?.themeType
        return .result()
    }

    /// Catches up with a Focus that changed without the app being told
    @MainActor
    static func sync() async {
        let filter = try? await ThemeFocusFilter.current
        Theme.focusTheme = filter?.theme?.themeType
    }
}

/// The raw values are saved by the system, so they must not change
enum FocusTheme: String, AppEnum {
    case light, dark, rose, extraDark, indigo, contrastDark, contrastLight, electric, classic, paper

    static var typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("focus_filter_theme_parameter", defaultValue: "Theme", table: "AppIntents")
    )

    static var caseDisplayRepresentations: [FocusTheme: DisplayRepresentation] = [
        .light: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_light", defaultValue: "Default Light", table: "AppIntents")),
        .dark: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_dark", defaultValue: "Default Dark", table: "AppIntents")),
        .rose: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_rose", defaultValue: "Rosé", table: "AppIntents")),
        .extraDark: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_extra_dark", defaultValue: "Extra Dark", table: "AppIntents")),
        .indigo: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_indigo", defaultValue: "Indigo", table: "AppIntents")),
        .contrastDark: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_contrast_dark", defaultValue: "Dark Contrast", table: "AppIntents")),
        .contrastLight: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_contrast_light", defaultValue: "Light Contrast", table: "AppIntents")),
        .electric: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_electric", defaultValue: "Electricity", table: "AppIntents")),
        .classic: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_classic", defaultValue: "Classic", table: "AppIntents")),
        .paper: DisplayRepresentation(title: LocalizedStringResource("focus_filter_theme_paper", defaultValue: "Paper", table: "AppIntents"))
    ]

    var themeType: Theme.ThemeType {
        switch self {
        case .light: .light
        case .dark: .dark
        case .rose: .rosé
        case .extraDark: .extraDark
        case .indigo: .indigo
        case .contrastDark: .contrastDark
        case .contrastLight: .contrastLight
        case .electric: .electric
        case .classic: .classic
        case .paper: .paper
        }
    }
}
#endif
