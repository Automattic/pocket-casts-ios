import SwiftUI
import EndOfYear

struct PlusOpaqueButtonStyle: ButtonStyle {
    let isLoading: Bool
    let plan: Plan
    let themeOverride: Theme?

    private var background: Color {
        if let themeOverride {
            return themeOverride.primaryInteractive01
        } else {
            return plan == .plus ? Color.plusBackgroundColor2 : Color.patronBackgroundColor
        }
    }

    private var foregroundColor: Color {
        if let themeOverride {
            return themeOverride.primaryInteractive02
        } else {
            return plan == .plus ? .plusButtonFilledTextColor : Color.patronButtonFilledTextColor
        }
    }

    init(isLoading: Bool = false, plan: Plan, themeOverride: Theme? = nil) {
        self.isLoading = isLoading
        self.plan = plan
        self.themeOverride = themeOverride
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .applyButtonFont()
            .frame(maxWidth: .infinity)
            .padding()

            .background(AnyView(background))
            .foregroundColor(foregroundColor)

            .cornerRadius(ViewConstants.buttonCornerRadius)
            .applyButtonEffect(isPressed: configuration.isPressed)
            .contentShape(Rectangle())
            .overlay(
                ZStack {
                    if isLoading {
                        Rectangle()
                            .overlay(AnyView(background))
                            .cornerRadius(ViewConstants.buttonCornerRadius)

                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: foregroundColor))
                    }
                }
            )
    }
}

struct PlusGradientFilledButtonStyle: ButtonStyle {
    let isLoading: Bool
    let plan: Plan

    private var background: any View {
        plan == .plus ? Color.plusGradient : Color.patronBackgroundColor
    }

    private var foregroundColor: Color {
        plan == .plus ? .plusButtonFilledTextColor : Color.patronButtonFilledTextColor
    }

    init(isLoading: Bool = false, plan: Plan) {
        self.isLoading = isLoading
        self.plan = plan
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration
            .label
            .applyButtonFont()
            .multilineTextAlignment(.center)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding()

            .background(AnyView(background))
            .foregroundColor(foregroundColor)

            .cornerRadius(ViewConstants.buttonCornerRadius)
            .applyButtonEffect(isPressed: configuration.isPressed)
            .contentShape(Rectangle())
            .overlay(
                ZStack {
                    if isLoading {
                        Rectangle()
                            .overlay(AnyView(background))
                            .cornerRadius(ViewConstants.buttonCornerRadius)

                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: foregroundColor))
                    }
                }
            )
    }
}

extension Color {
    static let plusGradient = LinearGradient(stops: [
        Gradient.Stop(color: .plusGradientColor1, location: 0.0822),
        Gradient.Stop(color: .plusGradientColor2, location: 0.9209)
    ], startPoint: .topLeading, endPoint: .topTrailing)

    static let plusGradientColor1 = Color(hex: "FED745")
    static let plusGradientColor2 = Color(hex: "FEB525")

    static let plusButtonFilledTextColor = Color.black
    static let patronButtonFilledTextColor = Color.white

    static let patronBackgroundColor = Color(hex: "6046F5")

    static let plusBackgroundColor2 = Color(hex: "FFD846")
}
