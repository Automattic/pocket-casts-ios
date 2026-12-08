import SwiftUI

/// A list view wrapper that can toggle a selection checkbox visible
///
/// See the [Preview](x-source-tag://MultiSelectRowPreview) for example usage
struct MultiSelectRow<Content: View>: View {
    /// Whether the row should display the select button in the row
    let showSelectButton: Bool

    /// Whether the select button should appear in its selected state
    let selected: Bool

    /// The spoken label of the select button
    let selectButtonLabel: String

    /// The row content to wrap
    let content: () -> Content

    /// Called when the selection toggle is tapped
    let onSelectionToggled: () -> Void

    @ScaledMetricWithMaxSize(relativeTo: .body, maxSize: .xxLarge) private var multiSelectButtonSize = 24
    @ScaledMetricWithMaxSize(relativeTo: .body, maxSize: .xxLarge) private var checkSize = 20
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let selectButtonSpacing = 15.0

    private let style = Style()

    var body: some View {
        let selectButtonInset = showSelectButton ? multiSelectButtonSize + selectButtonSpacing : 0

        content()
            .padding(.leading, dynamicTypeSize.isAccessibilitySize ? selectButtonInset : 0)
            .offset(x: dynamicTypeSize.isAccessibilitySize ? 0 : selectButtonInset)
            .overlay(alignment: .leading) {
                if showSelectButton {
                    buttonView.buttonize {
                        onSelectionToggled()
                    } customize: { config in
                        config.label.applyButtonEffect(isPressed: config.isPressed)
                    }
                    .accessibilityLabel(selectButtonLabel)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityTransition(.move(edge: .leading).combined(with: .opacity))
                }
            }
    }

    /// Customizes the selection button colors
    func selectButtonStyle(tintColor: Color, checkColor: Color, strokeColor: Color) -> Self {
        style.tint = tintColor
        style.check = checkColor
        style.stroke = strokeColor
        return self
    }

    // MARK: - Private

    /// The unselected select button
    private var buttonView: some View {
        Circle()
            .inset(by: 1)
            .stroke(style.stroke, lineWidth: 2)
            .frame(width: multiSelectButtonSize, height: multiSelectButtonSize)
            .overlay(selectedView)
    }

    /// The selected button state
    private var selectedView: some View {
        ZStack {
            Circle().fill(style.tint)

            Image(decorative: "discover_tick")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: checkSize)
                .foregroundStyle(style.check)
        }
        .opacity(selected ? 1 : 0)
        .animation(.linear(duration: 0.1), value: selected)
    }

    private class Style {
        var tint: Color = .white
        var check: Color = .black
        var stroke: Color = .white
    }
}

// MARK: - Previews

/// - Tag: MultiSelectRowPreview

struct MultiSelectRow_Previews: PreviewProvider {
    static var previews: some View {
        PreviewView()
    }

    private struct PreviewView: View {
        @State private var visible = false
        @State private var selected = false

        var body: some View {
            VStack(spacing: 20) {
                Button("Toggle Visible") {
                    withAnimation {
                        visible.toggle()
                    }
                }.buttonStyle(.borderedProminent)

                MultiSelectRow(showSelectButton: visible, selected: selected, selectButtonLabel: "Hello World") {
                    HStack {
                        Text("Hello World")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } onSelectionToggled: {
                    withAnimation {
                        selected.toggle()
                    }
                }
                .selectButtonStyle(tintColor: .black, checkColor: .white, strokeColor: .black)
                .padding()
                .background(Color.blue)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
