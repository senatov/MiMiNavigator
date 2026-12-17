import SwiftUI

// MARK: - Raised Breadcrumb Navigation
struct BreadcrumbNavigationStyle: ButtonStyle {
    let foreground: Color
    var highlighted = false
    var highlightColor = Color.accentColor
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hovering = false

    // MARK: - Keep Symbols and Labels Above the Glass
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && enabled
        let emphasized = highlighted || (hovering && enabled)
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        configuration.label
            .font(.system(size: 17, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(emphasized ? highlightColor : foreground)
            .opacity(enabled ? 1 : 0.48)
            .frame(minWidth: 30, minHeight: 28)
            .contentShape(Rectangle())
            .background {
                ZStack {
                    if reduceTransparency {
                        shape.fill(Color(nsColor: .controlBackgroundColor))
                    } else {
                        Color.clear.glassEffect(.regular.tint(highlightColor.opacity(emphasized ? 0.18 : 0.055)).interactive(), in: shape)
                    }
                    shape.fill(LinearGradient(
                        colors: [.white.opacity(pressed ? 0.04 : scheme == .dark ? 0.18 : 0.56),
                                 .clear, .black.opacity(pressed ? 0.12 : 0.06)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    shape.strokeBorder(LinearGradient(
                        colors: [.white.opacity(scheme == .dark ? 0.42 : 0.95), .black.opacity(0.30)],
                        startPoint: .top, endPoint: .bottom
                    ), lineWidth: 1)
                    if highlighted { shape.strokeBorder(highlightColor, lineWidth: 2) }
                }
                .shadow(color: .black.opacity(pressed ? 0.08 : 0.20), radius: pressed ? 0.5 : 1.25, y: pressed ? 0 : 1)
                .allowsHitTesting(false)
            }
            .offset(y: pressed ? 1 : 0)
            .onHover { hovering = $0 }
    }
}
