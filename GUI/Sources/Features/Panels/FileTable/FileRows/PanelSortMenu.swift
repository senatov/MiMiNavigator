import FileModelKit
import SwiftUI

// MARK: - Panel Sort Menu
struct PanelSortMenu: View {
    static let width: CGFloat = 124
    @Environment(AppState.self) private var appState
    let panelSide: FavPanelSide
    var showsColumnOptions = false
    @State private var showsColumnEditor = false

    // MARK: - Body
    var body: some View {
        HStack(spacing: 4) {
            Button {
                applySort(key: appState.sortKey, ascending: !appState.bSortAscending)
            } label: {
                Image(systemName: appState.bSortAscending ? "arrow.up" : "arrow.down")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 12, height: 12)
            }
            .buttonStyle(ParentStripButtonStyle(isHighlighted: false, isDropContact: false, keyboardPulse: false))
            .accessibilityLabel("Sort direction")
            .accessibilityValue(appState.bSortAscending ? "Ascending" : "Descending")
            .help(appState.bSortAscending ? "Ascending — click to sort descending" : "Descending — click to sort ascending")
            Menu {
                sortOption("Name", key: .name)
                sortOption("Date Modified", key: .date)
                sortOption("Extension", key: .type)
                sortOption("Size", key: .size)
                if showsColumnOptions {
                    Divider()
                    Button("Adjust Columns…") { showsColumnEditor = true }
                }
            } label: {
                Text(sortTitle).lineLimit(1)
            }
            .controlSize(.small)
            .accessibilityLabel("Sort by")
            .accessibilityValue(sortTitle)
            .help("Choose the sort field")
        }
        .popover(isPresented: $showsColumnEditor, arrowEdge: .bottom) {
            let layout = ColumnLayoutStore.shared.layout(for: panelSide)
            TableHeaderView(panelSide: panelSide, layout: layout)
                .frame(width: max(layout.containerWidth, 240))
                .padding(8)
        }
        .frame(width: Self.width)
    }

    // MARK: - Sort field option
    private func sortOption(_ title: String, key: SortKeysEnum) -> some View {
        Button {
            applySort(key: key, ascending: appState.bSortAscending)
        } label: {
            if appState.sortKey == key { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    private var sortTitle: String {
        switch appState.sortKey {
        case .date: "Modified"
        case .type: "Extension"
        default: ColumnID.allCases.first { $0.sortKey == appState.sortKey }?.title ?? "Sort"
        }
    }

    // MARK: - Apply Sort
    private func applySort(key: SortKeysEnum, ascending: Bool) {
        appState.focusedPanel = panelSide
        appState.updateSorting(key: key, ascending: ascending)
        if appState.tabManager(for: panelSide).activeViewMode == .thumbnail {
            appState.captureHistoryState(for: panelSide)
        }
        if key == .size {
            Task { @MainActor in
                _ = await DirectorySizeService.shared.hydrateCachedSizes(for: appState.displayedLeftFiles)
                _ = await DirectorySizeService.shared.hydrateCachedSizes(for: appState.displayedRightFiles)
                if appState.sortKey == .size { appState.updateSorting() }
            }
        }
    }
}
