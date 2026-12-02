import SwiftUI

// MARK: - Panel Sort Presentation Settings
struct PanelSortPresentationSettings: View {
    @Binding var selection: PanelSortPresentation

    // MARK: - Body
    var body: some View {
        SettingsGroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Text("File sort controls")
                    .font(.headline)
                Picker("File sort controls", selection: $selection) {
                    Text("Column Headers").tag(PanelSortPresentation.columnHeaders)
                    Text("Sort Menu").tag(PanelSortPresentation.menu)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HStack(alignment: .top, spacing: 12) {
                    SortPresentationPreview(presentation: .columnHeaders, isSelected: selection == .columnHeaders)
                    SortPresentationPreview(presentation: .menu, isSelected: selection == .menu)
                }
                .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Sort Presentation Preview
private struct SortPresentationPreview: View {
    let presentation: PanelSortPresentation
    let isSelected: Bool

    // MARK: - Body
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Label("Parent: Projects", systemImage: "arrowshape.turn.up.left")
                    .lineLimit(1)
                Spacer(minLength: 0)
                if presentation == .menu {
                    Label("Modified", systemImage: "arrow.down")
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .background(.background, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 25)
            .background(Color.primary.opacity(0.06))
            if presentation == .columnHeaders {
                HStack(spacing: 4) {
                    SortableHeader(title: "Name", sortKey: .name, currentKey: .date, ascending: false)
                    Divider()
                    SortableHeader(title: "Modified", sortKey: .date, currentKey: .date, ascending: false, compactSpacing: true)
                    Divider()
                    SortableHeader(title: "Size", sortKey: .size, currentKey: .date, ascending: false, compactSpacing: true)
                }
                .padding(.horizontal, 4)
                .frame(height: TableHeaderStyle.height)
                .background(TableHeaderStyle.backgroundColor)
            }
            Divider()
            HStack(spacing: 4) {
                Label("Notes.txt", systemImage: "doc.text")
                Spacer(minLength: 0)
                Text("Today")
                Spacer(minLength: 0)
                Text("12 KB")
            }
            .padding(6)
        }
        .font(.system(size: 10))
        .frame(maxWidth: .infinity)
        .background(.background, in: RoundedRectangle(cornerRadius: 6))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isSelected ? Color.accentColor : SettingsVisualStyle.hairline)
        }
        .allowsHitTesting(false)
    }
}
