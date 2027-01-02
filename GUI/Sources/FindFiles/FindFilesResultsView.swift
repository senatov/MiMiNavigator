// FindFilesResultsView.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 10.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Results table for Find Files - displays search results with context menu.
//   Columns: #, Name, Path, Date, Size, Match. All sortable except # and Match.
//   Icons: format artwork via SmartIconService - same as main panel.

import SwiftUI
import FindFilesKit

// MARK: - Results View

struct FindFilesResultsView: View {
    @Bindable var viewModel: FindFilesViewModel
    @Environment(\.scenePhase) private var scenePhase
    var appState: AppState?
    private let colorStore = ColorThemeStore.shared // @Observable singleton - no @State needed

    @State private var fittedWidths: [String: CGFloat] = [:]
    @State private var fitRevision = 0
    @State private var sortOrder = [KeyPathComparator(\FindFilesResult.fileName)]
    @State private var cachedSorted: [FindFilesResult] = []
    @State private var userHasSelected: Bool = false // stops auto-scroll when user clicks
    @State private var sortTask: Task<Void, Never>?
    @State private var columnCustomization: TableColumnCustomization<FindFilesResult>
    @State private var isResultsWindowKey = false
    @State private var hasMatchDetails = false
    @State private var matchColumnAutoHidden = false
    private static let columnsKey = "findFiles.columns.v2"
    private static let legacyColumnsKey = "findFiles.columns.v1"
    private static let matchAutoHiddenKey = "findFiles.matchAutoHidden.v1"

    init(viewModel: FindFilesViewModel, appState: AppState? = nil) {
        self.viewModel = viewModel
        self.appState = appState
        let stored = MiMiDefaults.shared.data(forKey: Self.columnsKey)
        let legacy = stored == nil ? MiMiDefaults.shared.data(forKey: Self.legacyColumnsKey) : nil
        let decoded = (stored ?? legacy).flatMap {
            try? JSONDecoder().decode(TableColumnCustomization<FindFilesResult>.self, from: $0)
        }
        var customization = decoded ?? TableColumnCustomization()
        if legacy != nil { customization.resetOrder() }
        customization[visibility: "number"] = .visible
        _columnCustomization = State(initialValue: customization)
        _matchColumnAutoHidden = State(initialValue: MiMiDefaults.shared.bool(forKey: Self.matchAutoHiddenKey))
    }

    private var theme: ColorTheme {
        colorStore.activeTheme
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.results.isEmpty && viewModel.searchState != .searching {
                emptyState
            } else {
                resultsToolbar
                resultsList
            }
        }
        .frame(minHeight: 120, idealHeight: 140)
        .onAppear { rebuildSort() }
        .onChange(of: viewModel.results.count) {
            scheduleSort()
            if viewModel.searchState == .searching && !userHasSelected,
               let last = cachedSorted.last
            {
                viewModel.selectedResult = last
            }
        }
        .onChange(of: sortOrder) { rebuildSort() }
        .onChange(of: viewModel.selectedResultIDs) {
            viewModel.selectedResult = viewModel.results.first {
                viewModel.selectedResultIDs.contains($0.id)
            }
            if viewModel.searchState == .searching {
                userHasSelected = !viewModel.selectedResultIDs.isEmpty
            }
        }
        .onChange(of: columnCustomization) {
            guard let data = try? JSONEncoder().encode(columnCustomization) else { return }
            MiMiDefaults.shared.set(data, forKey: Self.columnsKey)
        }
        .onChange(of: viewModel.searchState) {
            if viewModel.searchState == .searching { userHasSelected = false }
            if viewModel.searchState != .searching {
                cancelPendingSort()
                rebuildSort()
            }
        }
        .onDisappear { cancelPendingSort() }
    }

    // MARK: - Sort

    private func rebuildSort() {
        cachedSorted = viewModel.results.sorted(using: sortOrder)
        updateMatchColumnVisibility()
    }

    // MARK: - Cancel Pending Sort
    private func cancelPendingSort() {
        sortTask?.cancel()
        sortTask = nil
    }

    // MARK: - Schedule Sort
    private func scheduleSort() {
        if cachedSorted.isEmpty {
            rebuildSort()
            return
        }
        guard sortTask == nil else { return }
        sortTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            rebuildSort()
            sortTask = nil
        }
    }

    // MARK: - Fit Results Columns
    private func fitColumns() {
        fittedWidths = FindFilesResultsSizing.measure(viewModel.results)
        fitRevision += 1
    }

    // MARK: - Match Column Visibility
    private func updateMatchColumnVisibility() {
        hasMatchDetails = viewModel.results.contains { $0.matchContext != nil || $0.isPasswordProtected }
        let resolved = FindFilesResultsSizing.matchColumnVisibility(
            current: columnCustomization[visibility: "match"],
            autoHidden: matchColumnAutoHidden,
            hasDetails: hasMatchDetails
        )
        if columnCustomization[visibility: "match"] != resolved.visibility {
            columnCustomization[visibility: "match"] = resolved.visibility
        }
        let oldAutoHidden = matchColumnAutoHidden
        matchColumnAutoHidden = resolved.autoHidden
        if oldAutoHidden != matchColumnAutoHidden {
            MiMiDefaults.shared.set(matchColumnAutoHidden, forKey: Self.matchAutoHiddenKey)
        }
    }

    // MARK: - Cell Style
    private func cellStyle(for result: FindFilesResult) -> FindFilesResultCellStyle {
        FindFilesResultCellStyle(
            theme: theme,
            isSelected: viewModel.selectedResultIDs.contains(result.id),
            isWindowKey: isResultsWindowKey && scenePhase == .active
        )
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(
                systemName: viewModel.searchState == .idle
                    ? "magnifyingglass" : "doc.text.magnifyingglass"
            )
            .font(.system(size: 32))
            .foregroundStyle(.tertiary)
            Text(
                viewModel.searchState == .idle
                    ? "Enter search criteria and press Search"
                    : "No files found"
            )
            .font(DesignTokens.Typography.tableCell)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Results Table

    private var resultsToolbar: some View {
        HStack(spacing: 8) {
            Text("\(viewModel.selectedResultIDs.count) selected")
                .font(.body.monospacedDigit())
                .foregroundStyle(.primary)
            Spacer()
            DownToolbarButtonView(title: "Autofit", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right", iconTint: .blue) { fitColumns() }
            Menu {
                columnToggle("Name", id: "name")
                columnToggle("Location", id: "path")
                columnToggle("Date Modified", id: "date")
                columnToggle("Size", id: "size")
                columnToggle("Match", id: "match")
                Divider()
                Button("Reset Columns") {
                    columnCustomization = TableColumnCustomization()
                    updateMatchColumnVisibility()
                }
            } label: {
                Label("Columns", systemImage: "rectangle.split.3x1")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var resultsList: some View {
        let rowNumbers = Dictionary(uniqueKeysWithValues: cachedSorted.enumerated().map { ($0.element.id, $0.offset + 1) })
        return Table(
            cachedSorted,
            selection: $viewModel.selectedResultIDs,
            sortOrder: $sortOrder,
            columnCustomization: $columnCustomization
        ) {
            TableColumn("#") { result in
                FindFilesResultNumberCell(result: result, number: rowNumbers[result.id], style: cellStyle(for: result))
            }
            .width(min: 30, ideal: 36, max: 50)
            .customizationID("number")
            .disabledCustomizationBehavior([.reorder, .visibility])

            TableColumn("Name", value: \.fileName) { result in
                FindFilesResultNameCell(result: result, style: cellStyle(for: result))
            }
            .width(min: 140, ideal: 300, max: 650)
            .customizationID("name")

            TableColumn("Location", value: \.filePath) { result in
                FindFilesResultLocationCell(result: result, style: cellStyle(for: result))
            }
            .width(min: 160, ideal: 300, max: 650)
            .customizationID("path")

            TableColumn("Date Mod.", value: \.sortableDate) { result in
                FindFilesResultDateCell(result: result, style: cellStyle(for: result))
            }
            .width(min: 145, ideal: 160, max: 180)
            .customizationID("date")

            TableColumn("Size", value: \.fileSize) { result in
                FindFilesResultSizeCell(result: result, style: cellStyle(for: result))
            }
            .width(min: 90, ideal: 110, max: 160)
            .customizationID("size")

            TableColumn("Match") { result in
                FindFilesResultMatchCell(result: result, style: cellStyle(for: result))
            }
            .width(min: 80, ideal: 240, max: 420)
            .customizationID("match")
        }
        .contextMenu(forSelectionType: FindFilesResult.ID.self) { selection in
            resultContextMenu(selection: selection)
        } primaryAction: { selection in
            openSelectedResults(selection)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .accessibilityIdentifier("findFiles.resultsTable")
        .background(FindFilesResultsAutofit(widths: fittedWidths, revision: fitRevision) { isResultsWindowKey = $0 })
        .onKeyPress { press in
            guard !viewModel.selectedResultIDs.isEmpty else { return .ignored }
            switch press.key {
            case .return:
                openSelectedResults(viewModel.selectedResultIDs)
                return .handled
            case .delete:
                trashSelectedResults(viewModel.selectedResultIDs)
                return .handled
            default:
                return .ignored
            }
        }
    }

    // MARK: - Column Customization

    private func columnToggle(_ title: String, id: String) -> some View {
        Toggle(title, isOn: Binding(
            get: { columnCustomization[visibility: id] != .hidden },
            set: {
                columnCustomization[visibility: id] = $0 ? .visible : .hidden
                if id == "match" {
                    matchColumnAutoHidden = false
                    MiMiDefaults.shared.set(false, forKey: Self.matchAutoHiddenKey)
                }
            }
        ))
        .disabled(id == "match" && !hasMatchDetails)
    }
}
