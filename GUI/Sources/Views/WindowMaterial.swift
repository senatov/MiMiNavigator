import AppKit
import SwiftUI

// MARK: - Window materials
enum WindowMaterialStyle: String, CaseIterable {
    case defaults = "Defaults"
    case liquidGlass = "Liquid Glass"
    case translucent = "Translucent"
    case solid = "Solid"

    var usesWash: Bool { self == .liquidGlass || self == .translucent }

    // MARK: - Respect system transparency settings
    func resolved(reduceTransparency: Bool) -> Self {
        reduceTransparency && usesWash ? .solid : self
    }
}

// MARK: - Shared window preferences
struct WindowMaterialPreferences: DynamicProperty {
    static let styleKey = "appearance.windowMaterial"
    static let washKey = "appearance.surfaceWash"
    @AppStorage(styleKey) var style: WindowMaterialStyle = .defaults
    @AppStorage(washKey) var wash = 0.45
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var effectiveStyle: WindowMaterialStyle { style.resolved(reduceTransparency: reduceTransparency) }
    var coverage: Double { min(1, max(0, wash)) }

    // MARK: - Distribute wash across overlapping backgrounds
    func layerOpacity(count: Double) -> Double {
        1 - pow(1 - coverage, 1 / count)
    }
}

// MARK: - Window background
struct WindowMaterialBackground<Original: View>: View {
    let tint: Color
    var layerCount: Double = 1
    @ViewBuilder let original: () -> Original
    private var preferences = WindowMaterialPreferences()

    var body: some View {
        ZStack {
            switch preferences.effectiveStyle {
            case .defaults:
                original()
            case .liquidGlass, .translucent:
                BehindWindowMaterial()
                if preferences.effectiveStyle == .liquidGlass {
                    Color.clear.glassEffect(.regular, in: Rectangle())
                }
                tint.opacity(preferences.layerOpacity(count: layerCount))
            case .solid:
                Color(nsColor: .windowBackgroundColor)
                tint
                SolidWindowHighlight()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Behind-window blur
private struct BehindWindowMaterial: NSViewRepresentable {
    // MARK: - Create backdrop
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .underWindowBackground
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// MARK: - Panel surface opacity
extension EnvironmentValues {
    @Entry var panelSurfaceOpacity: Double = 1
    @Entry var solidWindowChrome = false
}

// MARK: - Main window surface
struct MainWindowMaterial: ViewModifier {
    private var preferences = WindowMaterialPreferences()
    // Window, panel backing, panel fill, zebra fill and row.
    private let layers = 5.0
    @Environment(\.colorScheme) private var scheme
    @AppStorage("windowToolbar.backgroundColor") private var backgroundHex = ""

    private var tint: Color {
        Color(hex: backgroundHex) ?? (scheme == .dark ? DesignTokens.card : WindowToolbarAppearanceDefaults.background)
    }

    func body(content: Content) -> some View {
        content
            .environment(\.solidWindowChrome, preferences.effectiveStyle == .solid)
            .environment(\.panelSurfaceOpacity, preferences.effectiveStyle.usesWash ? preferences.layerOpacity(count: layers) : 1)
            .background {
                WindowMaterialBackground(tint: tint, layerCount: layers) {
                    Color.clear
                }
                .ignoresSafeArea()
            }
    }
}


// MARK: - Classic opaque window highlight
struct SolidWindowHighlight: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(0.30), location: 0),
                .init(color: .white.opacity(0.08), location: 0.48),
                .init(color: .black.opacity(0.075), location: 0.49),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom
        )
        .allowsHitTesting(false)
    }
}
