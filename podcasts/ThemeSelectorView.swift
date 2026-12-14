import PocketCastsServer
import SwiftUI

struct ThemeSelectorView: View {
    @EnvironmentObject var theme: Theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var title: String
    var onThemeSelected: (Theme.ThemeType) -> Void
    var dismissAction: () -> Void
    @State var selectedTheme: Theme.ThemeType

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 2 : 3
        return Array(repeating: GridItem(.flexible(), alignment: .top), count: count)
    }

    var body: some View {
        ZStack {
            ThemeColor.primaryUi01(for: theme.activeTheme).color
                .ignoresSafeArea()
            ScrollView {
                HStack {
                    Text(title)
                        .font(.title2)
                        .fontWeight(.bold)
                        .textStyle(PrimaryText())
                        .padding()
                    Spacer()
                    ModalCloseButton(action: dismissAction)
                        .frame(width: 50)
                }
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(Theme.ThemeType.displayOrder, id: \.self) { currentTheme in
                        Button(action: {
                            onThemeSelected(currentTheme)
                        }) {
                            ThemePreviewView(themeType: currentTheme, isSelected: selectedTheme == currentTheme, isLocked: currentTheme.isPlusOnly && !SubscriptionHelper.hasActiveSubscription())
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 20)
            }
        }
    }
}

struct ThemePreviewView: View {
    @EnvironmentObject var theme: Theme

    @State var themeType: Theme.ThemeType
    @State var isSelected: Bool
    @State var isLocked: Bool

    var body: some View {
        VStack {
            ZStack(alignment: .bottomTrailing) {
                thumbnail
                    .shadow(radius: 6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isSelected ? ThemeColor.primaryField03Active(for: theme.activeTheme).color : Color.clear, lineWidth: 4)
                    )
                if isSelected {
                    Image("tickBlueCircle")
                } else if isLocked {
                    Image("plusGoldCircle")
                }
            }
            .accessibility(hidden: true)
            Text(themeType.description)
                .font(.footnote)
                .fontWeight(.medium)
                .textStyle(PrimaryText())
        }
        .opacity(isLocked ? 0.5 : 1)
        .accessibilityLabel(themeType.description)
        .accessibilityHint(isLocked ? L10n.accessibilityPlusOnly : "")
    }

    @ViewBuilder
    private var thumbnail: some View {
        if themeType == .paper {
            PaperThemeThumbnail()
        } else {
            Image(themeType.imageName)
        }
    }
}

private struct PaperThemeThumbnail: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Aa")
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(color(ThemeColor.primaryText01))
            ForEach(0 ..< 3, id: \.self) { _ in
                color(ThemeColor.primaryUi05).frame(height: 1)
                bar(color(ThemeColor.primaryText01), width: 84)
                bar(color(ThemeColor.primaryText02), width: 60)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 108, height: 148, alignment: .topLeading)
        .background(color(ThemeColor.primaryUi02))
        .clipShape(.rect(cornerRadius: 10))
    }

    private func color(_ token: (Theme.ThemeType?) -> UIColor) -> Color {
        Color(uiColor: token(.paper))
    }

    private func bar(_ color: Color, width: CGFloat) -> some View {
        Capsule()
            .fill(color)
            .frame(width: width, height: 4)
    }
}

struct ThemeSelectorView_Previews: PreviewProvider {
    static var previews: some View {
        ThemeSelectorView(title: L10n.appearanceThemeSelect, onThemeSelected: { _ in
        }, dismissAction: {}, selectedTheme: .dark)
            .environmentObject(Theme.shared)
    }
}
