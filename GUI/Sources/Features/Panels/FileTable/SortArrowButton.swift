import SwiftUI

// MARK: - Sort Arrow Button
struct SortArrowButton: View {
    let title: String
    let isActive: Bool
    let ascending: Bool
    let onSort: (() -> Void)?

    @State private var isHovering = false

    private var arrowName: String {
        isActive ? (ascending ? "chevron.up" : "chevron.down") : "chevron.up.chevron.down"
    }

    // MARK: - Body
    var body: some View {
        Button {
            onSort?()
        } label: {
            Image(systemName: arrowName)
                .font(.system(size: isActive ? 9 : 8, weight: .semibold))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                .frame(width: 19, height: 17)
                .background {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(isActive ? Color.accentColor.opacity(0.14) : Color.primary.opacity(isHovering ? 0.08 : 0))
                }
                .frame(width: 22, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel("Sort by \(title)")
        .accessibilityValue(isActive ? (ascending ? "Ascending" : "Descending") : "")
        .help(isActive ? (ascending ? "Sort descending" : "Sort ascending") : "Sort by \(title)")
    }
}
