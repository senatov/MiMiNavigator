// FileTableView.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.08.2024.
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: Main file table view with sortable, resizable columns
//
// Architecture:
//   - FileTableView+Subviews.swift   → View components (scroll, border, shortcuts)
//   - FileTableView+Actions.swift    → Action handlers
//   - FileTableView+State.swift      → State management (columns, sorting)

import Combine
import FileModelKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - File Table Rows
@MainActor
@Observable
final class FileTableRowState {
    var rows: [CustomFile] = []
    var indexByID: [CustomFile.ID: Int] = [:]
}

// MARK: - File Table View

/// Displays file list with sortable columns, keyboard navigation, and drag-drop support
struct FileTableView: View {
    @Environment(AppState.self) var appState
    @Environment(DragDropManager.self) var dragDropManager

    let panelSide: FavPanelSide
    /// NOTE: selectedID is mapped to visible row IDs (including synthetic parent row)
    @Binding var selectedID: CustomFile.ID?
    let onSelect: (CustomFile) -> Void
    let onDoubleClick: (CustomFile) -> Void

    // MARK: - Local State
    // sortKey and sortAscending live in AppState (single source of truth).
    // Local computed wrappers for convenience.
    var sortKey: SortKeysEnum {
        get { appState.sortKey }
        nonmutating set { appState.sortKey = newValue }
    }

    var sortAscending: Bool {
        get { appState.bSortAscending }
        nonmutating set { appState.bSortAscending = newValue }
    }

    @State var rowState = FileTableRowState()
    var cachedSortedRows: [CustomFile] { rowState.rows }
    var cachedIndexByID: [CustomFile.ID: Int] { rowState.indexByID }
    @State var navigationCallbackID = UUID()
    @State var sortTask: Task<Void, Never>?
    @State var sortGeneration: Int = 0
    @State var firstVisibleRow: Int = 0
    @State var isPanelDropTargeted: Bool = false

    /// Measured height of the scroll viewport — used to compute real pageStep
    @State var viewHeight: CGFloat = 400

    /// Reader fallback when the native scroll view is not available yet.
    @State var scrollAnchorID: CustomFile.ID? = nil
    @State var nativeScrollView: NSScrollView? = nil

    @State var showSpinner: Bool = false
    @State var spinnerTask: Task<Void, Never>? = nil

    @State var activeMenuTrackingCount: Int = 0
    @State var deferredFilesVersion: Int? = nil
    @State var activationRefreshTask: Task<Void, Never>? = nil

    /// True only when an explicit navigation occurred (directory change, back/forward, click-select).
    /// Background refreshes (periodic scan) must NOT scroll — it hijacks user's scroll position.
    @State var navigationScrollPending: Bool = true

    /// True when keyboard nav moved above the first file row → parent strip is highlighted
    var isParentStripHighlighted: Bool {
        get { appState[panel: panelSide].parentHighlighted }
        nonmutating set { appState[panel: panelSide].parentHighlighted = newValue }
    }
    @State var lastTopEdgeKeyPressAt: Date? = nil

    /// Throttle for PgUp/PgDown — prevents overwhelming with rapid keypresses
    let pageNavThrottle = KeypressThrottle(interval: 0.08)

    /// Wired to AppState loading flags — true while scanner refreshes this panel
    var isLoading: Bool {
        appState.isLoading(panelSide)
    }

    // MARK: - Column Layout
    let layout: ColumnLayoutModel

    // MARK: - Init
    init(
        panelSide: FavPanelSide,
        selectedID: Binding<CustomFile.ID?>,
        layout: ColumnLayoutModel,
        onSelect: @escaping (CustomFile) -> Void,
        onDoubleClick: @escaping (CustomFile) -> Void
    ) {
        self.panelSide = panelSide
        self._selectedID = selectedID
        self.layout = layout
        self.onSelect = onSelect
        self.onDoubleClick = onDoubleClick
    }

    // MARK: - Computed Properties
    var isFocused: Bool { appState.focusedPanel == panelSide }

    var sorter: TableFileSorter {
        TableFileSorter(
            sortKey: sortKey,
            ascending: sortAscending,
            excludeDirectoriesFromSorting: appState.excludeDirectoriesFromSorting,
            directoryNameAscending: appState.directoryNameAscending
        )
    }

    /// Number of fully visible rows based on measured viewport height.
    var visibleRowCount: Int {
        max(1, Int(floor(viewHeight / FilePanelStyle.rowHeight)))
    }

    var keyboardNav: TableKeyboardNavigation {
        TableKeyboardNavigation(
            files: cachedSortedRows,
            indexByID: cachedIndexByID,
            selectedID: $selectedID,
            onScrollToRow: { index, id in
                if let scrollView = nativeScrollView {
                    scrollNativeScrollView(scrollView, toRow: index)
                } else {
                    scrollAnchorID = nil
                    scrollAnchorID = id
                }
            },
            onSelect: onSelect,
            pageStep: visibleRowCount
        )
    }

    var dropHandler: TableDropHandler {
        TableDropHandler(
            panelSide: panelSide,
            appState: appState,
            dragDropManager: dragDropManager
        )
    }

    /// O(1) version counter for the currently displayed panel file list.
    var filesVersion: Int {
        panelSide == .left ? appState.leftFilesVersion : appState.rightFilesVersion
    }

    var files: [CustomFile] { appState.displayedFiles(for: panelSide) }

    var sortedRows: [CustomFile] { cachedSortedRows }

    var visibleWindow: Range<Int> {
        LargeDirectoryPolicy.visibleWindow(
            count: cachedSortedRows.count,
            firstVisible: firstVisibleRow,
            visibleCount: visibleRowCount
        )
    }

    func handleSortChange<T>(_: T) {
        recomputeSortedCache()
    }

    var body: some View {
        styledContentView
            .onAppear(perform: onAppear)
    }

}
