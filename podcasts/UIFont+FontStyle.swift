import CoreText
import UIKit
import SwiftUI

// MARK: - Pocket Casts Font

extension UIFont {
    /// Whether the app's font helpers use Retina, the Pocket Casts typeface, in place of the system font. Set by `Theme`.
    static var usesPocketCastsFont = false

    /// The face that stands in for the system serif, or `nil` for New York. Set by `Theme`.
    static var serifFace: String?

    private static let pocketCastsFaces = ["Book", "Medium", "Bold", "Black"]

    /// The font files aren't in the repository, so a build without them keeps the system font
    private static let pocketCastsFontURLs: [String: URL] = {
        var urls = [String: URL]()
        for face in pocketCastsFaces {
            guard let url = Bundle.main.url(forResource: "Retina-\(face)", withExtension: "ttf") else { continue }

            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            urls[face] = url
        }
        return urls
    }()

    private static func pocketCastsFace(for weight: UIFont.Weight) -> String {
        if weight.rawValue >= UIFont.Weight.heavy.rawValue { return "Black" }
        if weight.rawValue >= UIFont.Weight.bold.rawValue { return "Bold" }
        if weight.rawValue >= UIFont.Weight.medium.rawValue { return "Medium" }
        return "Book"
    }

    /// Retina in the given weight, or `nil` when it isn't in use
    static func pocketCasts(ofSize size: CGFloat, weight: UIFont.Weight) -> UIFont? {
        guard usesPocketCastsFont else { return nil }

        let face = pocketCastsFace(for: weight)
        guard pocketCastsFontURLs[face] != nil else { return nil }

        return UIFont(name: "Retina\(face)-Regular", size: size)
    }

    /// Declares Retina to a web view, which can't see the fonts the app registers
    static let pocketCastsFontCSS: String = ["Book", "Bold"].compactMap { face in
        guard let url = pocketCastsFontURLs[face], let data = try? Data(contentsOf: url) else { return nil }

        let weight = face == "Bold" ? "600 900" : "100 500"
        return "@font-face { font-family: 'PocketCasts'; font-weight: \(weight); src: url(data:font/ttf;base64,\(data.base64EncodedString())) format('truetype'); } "
    }.joined()
}

extension UIFont {
    /// Returns a dynamically sizing font with a custom TextStyle and Weight, and is scaled based off the default size category (large)
    static func font(with style: UIFont.TextStyle,
                     weight: UIFont.Weight = .regular,
                     maxSizeCategory: UIContentSizeCategory = .accessibilityExtraExtraExtraLarge) -> UIFont {
        let defaultPointSize = pointSize(for: style, sizeCategory: .large)
        return font(ofSize: defaultPointSize, weight: weight, scalingWith: style, maxSizeCategory: maxSizeCategory)
    }

    /// Returns a dynamically sizing font based of the given defaultSize for the specified `UIFont.TextStyle` and `UIFont.Weight`
    ///
    /// When the current size category is set to the default (.large) the font will be set to `size` and as the size category changes it will be scaled your custom size and the `scalingStyle`.
    ///
    /// Example: Starting at the .large size category, a .body `TextStyle`, will have a pointSize of 17, and will scale to 19, 21, and 23 as the size category increases.
    ///
    /// However if you specified 18 as the default size, then its scale, from .large, would be: 18, 20, 22, and 23 at the largest size category `.accessibilityExtraExtraExtraLarge`
    ///
    /// - Parameters:
    ///   - size: The base font size to use for the font
    ///   - scalingStyle: The `UIFont.TextStyle` to scale the font with
    ///   - weight: The `UIFont.Weight` to use
    ///   - maxSize: When the `maxSize` category is set, the max font size will be limited to this category.
    static func font(ofSize size: CGFloat,
                     weight: UIFont.Weight = .regular,
                     scalingWith style: UIFont.TextStyle,
                     design: UIFontDescriptor.SystemDesign = .default,
                     maxSizeCategory: UIContentSizeCategory = .accessibilityExtraExtraExtraLarge) -> UIFont {
        // Get the basic system font for the given size and weight that we can scale from
        let font = pocketCasts(ofSize: size, weight: weight) ?? systemFont(ofSize: size, weight: weight).withDesign(design)

        // Setup the metrics for the font style we'll scale with
        let metrics = UIFontMetrics(forTextStyle: style)

        // Scale the given point size up to the largest size category that we'll allow
        let maxPointSize = metrics.scaledValue(for: size, compatibleWith: UITraitCollection(preferredContentSizeCategory: maxSizeCategory))

        return metrics.scaledFont(for: font, maximumPointSize: maxPointSize)
    }

    func italic() -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(fontDescriptor.symbolicTraits.union(.traitItalic)) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }

    func withDesign(_ design: UIFontDescriptor.SystemDesign) -> UIFont {
        if design == .serif, let serifFace = UIFont.serifFace, let font = UIFont(name: serifFace, size: pointSize) {
            return font
        }
        guard let descriptor = fontDescriptor.withDesign(design) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }

    /// Calculates the point size for a font style with the specified size category
    static func pointSize(for style: UIFont.TextStyle, sizeCategory: UIContentSizeCategory) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: sizeCategory)
        return UIFontDescriptor.preferredFontDescriptor(withTextStyle: style, compatibleWith: traits).pointSize
    }
}

// MARK: - SwiftUI Support

public extension View {
    func font(size: Double? = nil,
              style: Font.TextStyle,
              weight: Font.Weight = .regular,
              design: Font.Design? = nil,
              maxSizeCategory: UIContentSizeCategory = .accessibilityExtraExtraExtraLarge) -> some View {
        return modifier(DynamicallyScalableFont(size: size, style: style, weight: weight, design: design, maxSizeCategory: maxSizeCategory))
    }
}

public extension Font {
    /// The font `View.font(size:style:weight:)` applies, for where a `Font` is needed instead: styling
    /// the parts of a concatenated `Text`, say.
    static func scaled(size: Double? = nil,
                       style: Font.TextStyle,
                       weight: Font.Weight = .regular,
                       design: Font.Design? = nil,
                       sizeCategory: ContentSizeCategory,
                       maxSizeCategory: UIContentSizeCategory = .accessibilityExtraExtraExtraLarge) -> Font {
        // Setup the metrics for the font style we'll scale with
        let metrics = UIFontMetrics(forTextStyle: style.UIFontTextStyle)
        let size = size ?? UIFont.pointSize(for: style.UIFontTextStyle, sizeCategory: UIContentSizeCategory.large)

        // Scale the given point size up to the largest size that we'll allow
        let maxPointSize = metrics.scaledValue(for: size, compatibleWith: UITraitCollection(preferredContentSizeCategory: maxSizeCategory))

        // Scale the point size to the current size category, then limit it to the maximum point size
        let scaledSize = min(maxPointSize, metrics.scaledValue(for: size, compatibleWith: sizeCategory.traitCollection))

        if design == nil, let font = UIFont.pocketCasts(ofSize: scaledSize, weight: weight.UIFontWeight) {
            return .custom(font.fontName, fixedSize: scaledSize)
        }

        if design == .serif, let serifFace = UIFont.serifFace {
            return .custom(serifFace, fixedSize: scaledSize)
        }

        return .system(size: scaledSize, weight: weight, design: design)
    }
}

private struct DynamicallyScalableFont: ViewModifier {
    @Environment(\.sizeCategory) var sizeCategory

    var size: Double?
    var style: Font.TextStyle
    var weight: Font.Weight = .regular
    var design: Font.Design? = nil
    var maxSizeCategory: UIContentSizeCategory = .accessibilityExtraExtraExtraLarge

    func body(content: Content) -> some View {
        content.font(.scaled(size: size, style: style, weight: weight, design: design, sizeCategory: sizeCategory, maxSizeCategory: maxSizeCategory))
    }
}

// MARK: - Enums to map SwiftUI -> UIKit font types

private extension ContentSizeCategory {
    var traitCollection: UITraitCollection {
        UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory)
    }

    var UIContentSizeCategory: UIContentSizeCategory {
        switch self {
        case .extraSmall:
            return .extraSmall
        case .small:
            return .small
        case .medium:
            return .medium
        case .large:
            return .large
        case .extraLarge:
            return .extraLarge
        case .extraExtraLarge:
            return .extraExtraLarge
        case .extraExtraExtraLarge:
            return .extraExtraExtraLarge
        case .accessibilityMedium:
            return .accessibilityMedium
        case .accessibilityLarge:
            return .accessibilityLarge
        case .accessibilityExtraLarge:
            return .accessibilityExtraLarge
        case .accessibilityExtraExtraLarge:
            return .accessibilityExtraExtraLarge
        case .accessibilityExtraExtraExtraLarge:
            return .accessibilityExtraExtraLarge
        @unknown default:
            return .large
        }
    }
}

private extension Font.Weight {
    var UIFontWeight: UIFont.Weight {
        switch self {
        case .black, .heavy:
            return .heavy
        case .bold:
            return .bold
        case .semibold, .medium:
            return .medium
        default:
            return .regular
        }
    }
}

private extension Font.TextStyle {
    var UIFontTextStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle:
            return .largeTitle
        case .title:
            return .title1
        case .title2:
            return .title2
        case .title3:
            return .title3
        case .headline:
            return .headline
        case .subheadline:
            return .subheadline
        case .body:
            return .body
        case .callout:
            return .callout
        case .footnote:
            return .footnote
        case .caption:
            return .caption1
        case .caption2:
            return .caption2
        @unknown default:
            return .body
        }
    }
}

// MARK: - ScaledMetricWithMaxSize

/// `ScaledMetricWithMaxSize` provides the same functionality as the [@ScaledMetric](https://developer.apple.com/documentation/swiftui/scaledmetric) property wrapper, however it also adds the ability to limit the maximum size of the value.
///
/// This allows you to create custom values that scale along with the dynamic text size, such as scaling an icon or padding.
///
///
@propertyWrapper
public struct ScaledMetricWithMaxSize<Value>: DynamicProperty where Value: BinaryFloatingPoint {
    @Environment(\.dynamicTypeSize) var dynamicTypeSize

    private let baseValue: Value
    private let textStyle: Font.TextStyle
    private let maxTypeSize: DynamicTypeSize

    public var wrappedValue: Value {
        let size = min(dynamicTypeSize, maxTypeSize)
        let metrics = UIFontMetrics(forTextStyle: textStyle.UIFontTextStyle)
        let traits = UITraitCollection(preferredContentSizeCategory: size.UIContentSizeCategory)

        return Value(metrics.scaledValue(for: Double(baseValue), compatibleWith: traits))
    }

    public init(wrappedValue: Value = .zero, relativeTo textStyle: Font.TextStyle, maxSize: DynamicTypeSize) {
        self.baseValue = wrappedValue
        self.textStyle = textStyle
        self.maxTypeSize = maxSize
    }
}

private extension DynamicTypeSize {
    var UIContentSizeCategory: UIContentSizeCategory {
        switch self {
        case .xSmall:
            return .extraSmall
        case .small:
            return .small
        case .medium:
            return .medium
        case .large:
            return .large
        case .xLarge:
            return .extraLarge
        case .xxLarge:
            return .extraExtraLarge
        case .xxxLarge:
            return .extraExtraExtraLarge
        case .accessibility1:
            return .accessibilityMedium
        case .accessibility2:
            return .accessibilityLarge
        case .accessibility3:
            return .accessibilityExtraLarge
        case .accessibility4:
            return .accessibilityExtraExtraLarge
        case .accessibility5:
            return .accessibilityExtraExtraExtraLarge
        @unknown default:
            return .large
        }
    }
}
