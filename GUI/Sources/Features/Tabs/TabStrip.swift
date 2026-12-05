import SwiftUI

// MARK: - Shared Horizontal Tab Strip
struct TabStrip<Item: Identifiable, Content: View>: View {
    let items: [Item]
    let selection: Item.ID
    var alignment: UnitPoint = .leading
    @ViewBuilder let content: (Item) -> Content

    // MARK: - Body
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        HStack(spacing: 0) {
                            if item.id != items.first?.id {
                                TabSeparator()
                            }
                            content(item)
                        }
                        .id(item.id)
                    }
                }
            }
            .defaultScrollAnchor(alignment, for: .alignment)
            .onChange(of: selection, initial: true) { previous, current in
                if previous == current {
                    proxy.scrollTo(current, anchor: .center)
                } else {
                    withAnimation(.easeInOut(duration: 0.12)) {
                        proxy.scrollTo(current, anchor: .center)
                    }
                }
            }
        }
    }
}

// MARK: - Fixed Tab Option
struct FixedTabOption<ID: Hashable>: Identifiable {
    let id: ID
    let title: String
    let icon: String
}

// MARK: - Fixed Tab Strip
struct FixedTabStrip<ID: Hashable>: View {
    let options: [FixedTabOption<ID>]
    let selection: ID
    var alignment: UnitPoint = .leading
    let onSelect: (ID) -> Void
    private var fontPreference = TabFontPreference()
    @Environment(\.controlActiveState) private var activeState

    // MARK: - Body
    var body: some View {
        let font = fontPreference.font
        TabStrip(items: options, selection: selection, alignment: alignment) { option in
            FixedTabButton(
                title: option.title,
                icon: option.icon,
                font: font,
                isSelected: option.id == selection,
                isFocused: activeState != .inactive,
                action: { onSelect(option.id) }
            )
        }
    }
}

// MARK: - Fixed Tab Button
private struct FixedTabButton: View {
    let title: String
    let icon: String
    let font: NSFont
    let isSelected: Bool
    let isFocused: Bool
    let action: () -> Void
    @State private var isHovered = false

    // MARK: - Body
    var body: some View {
        Button(action: action) {
            TabFace(
                title: title,
                systemIcon: icon,
                font: font,
                isSelected: isSelected,
                isFocused: isFocused,
                isHovered: isHovered,
                usesPaletteIcon: true
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.easeOut(duration: 0.10), value: isSelected)
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
