import Foundation
import PocketCastsUtils
import SwiftUI

extension UIColor {
    var color: Color {
        Color(self)
    }

    func readable(onDarkBackground background: UIColor) -> UIColor {
        var result = self
        for whiteAmount in stride(from: 0.05, through: 1, by: 0.05) {
            if result.color.contrast(with: background.color) >= 4.5 { break }
            result = UIColor.calculateColor(orgColor: self, overlayColor: UIColor.white.withAlphaComponent(whiteAmount))
        }
        return result
    }
}

extension ThemeColor {
    /// The themed tint for a navigation bar button, or `nil` when Liquid Glass is enabled so the
    /// button adopts the system glass tint instead of a flat color.
    static func navBarTint(_ color: UIColor) -> Color? {
        LiquidGlass.isEnabled ? nil : color.color
    }
}
