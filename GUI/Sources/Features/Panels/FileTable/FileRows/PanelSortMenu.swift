import FileModelKit
import SwiftUI

// MARK: - Panel Sort Menu
struct PanelSortMenu: View {
    static let width: CGFloat = 115
    @Environment(AppState.self) private var appState
    let panelSide: FavPanelSide
    var showsColumnOptions = false
    @State private var showsColumnEditor = false

    // MARK: - Body
    var body: some View {
        Menu {
            Picker("Sort By", selection: Binding(
                get: { appState.sortKey },
                set: { applySort(key: $0, ascending: true) }
            )) {
                Text("Name").tag(SortKeysEnum.name)
                Text("Date Modified").tag(SortKeysEnum.date)
                Text("Extension").tag(SortKeysEnum.type)
                Text("Size").tag(SortKeysEnum.size)
            }
            Divider()
            Picker("Direction", selection: Binding(
                get: { appState.bSortAscending },
                set: { applySort(key: appState.sortKey, ascending: $0) }
            )) {
                Text("Ascending").tag(true)
                Text("Descending").tag(false)
            }
            if showsColumnOptions {
                Divider()
                Button("Adjust Columns…") { showsColumnEditor = true }
            }
        } label: {
            Label(sortTitle, systemImage: appState.bSortAscending ? "arrow.up" : "arrow.down")
                .lineLimit(1)
        }
        .popover(isPresented: $showsColumnEditor, arrowEdge: .bottom) {
            let layout = ColumnLayoutStore.shared.layout(for: panelSide)
            TableHeaderView(panelSide: panelSide, layout: layout)
                .frame(width: max(layout.containerWidth, 240))
                .padding(8)
        }
        .controlSize(.small)
        .frame(width: Self.width)
        .accessibilityLabel("Sort files")
        .accessibilityValue("\(sortTitle), \(appState.bSortAscending ? "ascending" : "descending")")
        .help("Sort files")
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
        if key == .size {
            Task { @MainActor in
                _ = await DirectorySizeService.shared.hydrateCachedSizes(for: appState.displayedLeftFiles)
                _ = await DirectorySizeService.shared.hydrateCachedSizes(for: appState.displayedRightFiles)
                if appState.sortKey == .size { appState.updateSorting() }
            }
        }
    }
}
