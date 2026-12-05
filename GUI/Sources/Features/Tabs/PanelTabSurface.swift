import SwiftUI

// MARK: - Shared Panel Tab Surface
struct PanelTabSurface: View {
    let isActive: Bool
    var isPanelFocused = true
    var isHovered = false
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("tabs.appearance.bottomRadius") private var bottomRadius = TabAppearance.bottomRadius
    @AppStorage("tabs.appearance.inactivePanelOpacity") private var inactivePanelOpacity = TabAppearance.inactivePanelOpacity
    @AppStorage("tabs.appearance.focusedBackground") private var focusedBackgroundHex = TabAppearance.focusedBackground
    @AppStorage("tabs.appearance.unfocusedBackground") private var unfocusedBackgroundHex = TabAppearance.unfocusedBackground
    // MARK: - Body
    var body: some View {
        compactSurface
            .overlay {
                compactShape.strokeBorder(
                    isActive && isPanelFocused ? activeBorder.opacity(0.9) : inactiveBorder.opacity(isActive || isHovered ? 0.75 : 0.58),
                    lineWidth: isActive ? 0.85 : 0.75
                )
            }
    }

    // MARK: - Compact Surface
    @ViewBuilder
    private var compactSurface: some View {
        if isActive {
            compactShape
                .fill(selectedBackground.opacity(isPanelFocused ? 0.45 : inactivePanelOpacity * 0.45))
                .glassEffect(.regular.tint(selectedBackground.opacity(isPanelFocused ? 0.7 : inactivePanelOpacity * 0.55)), in: compactShape)
        } else {
            compactShape.fill(background(focused: false).opacity(isHovered ? 0.55 : 0.25))
        }
    }

    // MARK: - Compact Shape
    private var compactShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 2,
            bottomLeadingRadius: CGFloat(bottomRadius),
            bottomTrailingRadius: CGFloat(bottomRadius),
            topTrailingRadius: 2
        )
    }

    private var activeBorder: Color {
        Color(#colorLiteral(red: 0.25, green: 0.58, blue: 0.93, alpha: 1))
    }

    private var selectedBackground: Color {
        background(focused: isPanelFocused)
    }

    // MARK: - Appearance Background
    private func background(focused: Bool) -> Color {
        let hex = focused ? focusedBackgroundHex : unfocusedBackgroundHex
        let defaultHex = focused ? TabAppearance.focusedBackground : TabAppearance.unfocusedBackground
        let darkHex = focused ? TabAppearance.darkFocusedBackground : TabAppearance.darkUnfocusedBackground
        return Color(hex: colorScheme == .dark && hex == defaultHex ? darkHex : hex)
            ?? Color(nsColor: .controlBackgroundColor)
    }

    private var inactiveBorder: Color {
        Color(#colorLiteral(red: 0.49, green: 0.52, blue: 0.57, alpha: 1))
    }

}
