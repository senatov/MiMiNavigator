import AppKit
import SwiftUI

// MARK: - Tab Appearance Defaults
enum TabAppearance {
    static let fontSize = 13.0
    // MARK: - Compact Tab Height
    static func compactTabHeight(for font: NSFont) -> CGFloat {
        max(22, ceil(font.ascender - font.descender + max(0, font.leading)) + 4)
    }
    static let separatorColor = "#858B94"
    static let separatorWidth = 0.75
    static let separatorShadow = 0.15
    static let bottomRadius = 12.0
    static let inactivePanelOpacity = 0.65
    static let focusedBackground = "#EAF3FC"
    static let unfocusedBackground = "#EAEAEA"
    static let focusedText = "#5E5E5E"
    static let unfocusedText = "#656B74"
    static let darkFocusedBackground = "#415A78"
    static let darkUnfocusedBackground = "#424A58"
    static let darkFocusedText = "#F3F7FC"
    static let darkUnfocusedText = "#D4DCE8"
}

// MARK: - Tab Font Preference
struct TabFontPreference: DynamicProperty {
    @AppStorage("tabs.appearance.font") private var archive = Data()
    @AppStorage("tabs.appearance.typeface") private var legacyTypeface = "System"
    @AppStorage("tabs.appearance.fontSize") private var legacySize = TabAppearance.fontSize

    // MARK: - Font
    var font: NSFont {
        let system = NSFont.systemFont(ofSize: legacySize, weight: .light)
        guard !archive.isEmpty else {
            let design: NSFontDescriptor.SystemDesign = switch legacyTypeface {
            case "Rounded": .rounded
            case "Serif": .serif
            case "Monospaced": .monospaced
            default: .default
            }
            guard let descriptor = system.fontDescriptor.withDesign(design) else { return system }
            return NSFont(descriptor: descriptor, size: legacySize) ?? system
        }
        return (try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSFont.self, from: archive)) ?? system
    }

    // MARK: - Store Font
    func store(_ font: NSFont) {
        guard let data = try? NSKeyedArchiver.archivedData(withRootObject: font, requiringSecureCoding: true) else { return }
        archive = data
    }

    // MARK: - Reset Font
    func reset() {
        archive = Data()
        legacyTypeface = "System"
        legacySize = TabAppearance.fontSize
    }
}

// MARK: - Shared Tab Face
struct TabFace: View {
    let title: String
    let systemIcon: String
    let font: NSFont
    let isSelected: Bool
    let isFocused: Bool
    var isHovered = false
    var usesPaletteIcon = false
    var trailingInset: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("tabs.appearance.focusedText") private var focusedTextHex = TabAppearance.focusedText
    @AppStorage("tabs.appearance.unfocusedText") private var unfocusedTextHex = TabAppearance.unfocusedText

    // MARK: - Body
    var body: some View {
        HStack(spacing: 5) {
            icon
                .font(.system(size: 11, weight: .regular))
                .frame(width: 13)
                .accessibilityHidden(true)
            Text(title)
                .font(Font(font))
                .lineLimit(1)
                .foregroundStyle(textColor)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 7)
        .padding(.trailing, trailingInset)
        .frame(minWidth: 56, maxWidth: max(172, font.pointSize * 9), alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: TabAppearance.compactTabHeight(for: font))
        .background {
            PanelTabSurface(isActive: isSelected, isPanelFocused: isFocused, isHovered: isHovered)
        }
        .contentShape(Rectangle())
    }

    // MARK: - Icon
    @ViewBuilder
    private var icon: some View {
        if usesPaletteIcon {
            Image(systemName: systemIcon)
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.blue, Color.orange)
        } else {
            Image(systemName: systemIcon)
                .foregroundStyle(isSelected && isFocused ? Color.accentColor : .secondary)
        }
    }

    // MARK: - Text Color
    private var textColor: Color {
        let focusedSelection = isFocused && isSelected
        let stored = focusedSelection ? focusedTextHex : unfocusedTextHex
        let standard = focusedSelection ? TabAppearance.focusedText : TabAppearance.unfocusedText
        let dark = focusedSelection ? TabAppearance.darkFocusedText : TabAppearance.darkUnfocusedText
        return Color(hex: colorScheme == .dark && stored == standard ? dark : stored) ?? .primary
    }
}

// MARK: - Tab Separator
struct TabSeparator: View {
    @AppStorage("tabs.appearance.separatorColor") private var color = TabAppearance.separatorColor
    @AppStorage("tabs.appearance.separatorWidth") private var width = TabAppearance.separatorWidth
    @AppStorage("tabs.appearance.separatorShadow") private var shadow = TabAppearance.separatorShadow

    // MARK: - Body
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 6, y: 1))
            path.addLine(to: CGPoint(x: 2, y: 15))
        }
        .stroke(
            Color(hex: color) ?? Color(nsColor: .separatorColor),
            style: StrokeStyle(lineWidth: width, lineCap: .round)
        )
        .shadow(color: .black.opacity(shadow), radius: 1, x: 1, y: 0.5)
        .frame(width: 8, height: 16)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
