// DirectoryTreeView.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 24.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Lazy expandable directory tree panel mode.

import AppKit
import FileModelKit
import SwiftUI

// MARK: - Directory Tree View
struct DirectoryTreeView: View {
    @Environment(AppState.self) private var appState
    @Environment(DragDropManager.self) private var dragDropManager
    let files: [CustomFile]
    let selectedID: CustomFile.ID?
    let panelSide: FavPanelSide
    @Bindable var layout: ColumnLayoutModel
    let onSelect: (CustomFile) -> Void
    let onDoubleClick: (CustomFile) -> Void
    @State private var model = DirectoryTreeModel()
    @State private var autoFitTask: Task<Void, Never>?
    @State private var hasScrollableContent = false
    private var isLocal: Bool { !AppState.isRemotePath(appState.url(for: panelSide)) }

    private var currentPath: String {
        appState.path(for: panelSide)
    }

    private var filesSignature: Int {
        var hasher = Hasher()
        hasher.combine(currentPath)
        hasher.combine(appState.showHiddenFilesSnapshot())
        hasher.combine(files.count)
        for file in files {
            hasher.combine(file.id)
            hasher.combine(file.pathStr)
            hasher.combine(file.isDirectory)
            hasher.combine(file.modifiedDate?.timeIntervalSince1970 ?? 0)
        }
        return hasher.finalize()
    }

    // MARK: - Body
    var body: some View {
        PanelScrollView(hasScrollableContent: hasScrollableContent) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(model.rows) { item in treeRow(item) }
            }
            .padding(.vertical, 1)
            .scrollTargetLayout()
        }
        .scrollPosition($model.position)
        .onScrollGeometryChange(for: Int.self) { geometry in
            max(1, Int(geometry.containerSize.height / FilePanelStyle.rowHeight))
        } action: { _, count in model.pageSize = count }
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height > $0.containerSize.height + 1 } action: { _, scrollable in
            hasScrollableContent = scrollable
        }
        .background(treeBackground)
        .clipped()
        .contextMenu { panelBackgroundMenu }
        .onAppear {
            model.register(in: appState, panel: panelSide)
            prepareTreeForCurrentPath()
        }
        .onDisappear {
            model.cancel()
            autoFitTask?.cancel()
            if appState.navigationCallbacks[panelSide]?.ownerID == model.owner {
                appState.navigationCallbacks[panelSide] = nil
            }
        }
        .onChange(of: model.rows.count) { _, _ in scheduleTreeAutoFit(reason: "rows") }
        .onChange(of: FilePanelStyle.iconSize) { _, _ in scheduleTreeAutoFit(reason: "icons") }
        .onChange(of: UserPreferences.shared.snapshot.autoFitColumnsOnNavigate) { _, enabled in
            if enabled { scheduleTreeAutoFit(reason: "enabled") }
        }
        .onChange(of: layout.fixedColumns.map(\.id)) { _, _ in scheduleTreeAutoFit(reason: "columns") }
        .onChange(of: layout.isColumnReorderActive) { _, active in
            if !active { scheduleTreeAutoFit(reason: "reorder") }
        }
        .onChange(of: filesSignature) { _, _ in prepareTreeForCurrentPath() }
        .onChange(of: appState.sortKey) { _, _ in resortLoadedChildrenAndFit() }
        .onChange(of: appState.bSortAscending) { _, _ in resortLoadedChildrenAndFit() }
        .onChange(of: appState.excludeDirectoriesFromSorting) { _, _ in resortLoadedChildrenAndFit() }
        .onChange(of: appState.directoryNameAscending) { _, _ in resortLoadedChildrenAndFit() }
    }

    // MARK: - Tree Rows
    private func treeRow(_ item: DirectoryTreeItem) -> some View {
        DirectoryTreeRow(
            file: item.file,
            depth: item.depth,
            isExpanded: model.expanded.contains(item.file.pathStr),
            isSelected: selectedID == item.file.id,
            isMarked: appState.isMarked(item.file, on: panelSide),
            readError: model.errors[item.file.pathStr],
            isEmpty: model.isEmpty(item.file),
            isExpandableDirectory: isLocal && isExpandableDirectory(item.file),
            isLoadingSubtree: model.loading.contains(item.file.pathStr),
            panelSide: panelSide,
            layout: layout,
            onToggle: { model.toggle(item.file, recursive: false, state: appState) },
            onToggleSubtree: { model.toggle(item.file, recursive: true, state: appState) },
            onSelect: { onSelect(item.file) },
            onDoubleClick: { activate(item.file) },
            onDrop: { droppedFiles in drop(droppedFiles, on: item.file) }
        )
    }

    // MARK: - Row Actions
    private func isExpandableDirectory(_ file: CustomFile) -> Bool {
        !file.isParentEntry && file.nameStr != ".." && (file.isDirectory || file.isSymbolicDirectory)
    }

    // MARK: - Activate Row
    private func activate(_ file: CustomFile) {
        if isLocal && isExpandableDirectory(file) {
            model.toggle(file, recursive: false, state: appState)
        } else {
            onDoubleClick(file)
        }
    }

    // MARK: - Drop Files
    private func drop(_ droppedFiles: [CustomFile], on file: CustomFile) -> Bool {
        guard isExpandableDirectory(file) else { return false }
        guard !droppedFiles.isEmpty else { return false }
        let destination = appState.remoteURL(for: file.pathStr, on: panelSide) ?? file.urlValue
        return dragDropManager.prepareTransfer(files: droppedFiles, to: destination, from: dragDropManager.dragSourcePanelSide)
    }

    // MARK: - Synchronize Tree
    private func prepareTreeForCurrentPath() {
        model.update(files, path: currentPath, local: isLocal, state: appState)
        scheduleTreeAutoFit(reason: "prepare")
    }

    // MARK: - Sort Branches
    private func resortLoadedChildrenAndFit() {
        model.sort(using: appState)
        scheduleTreeAutoFit(reason: "sort")
    }

    // MARK: - Schedule Column Fit
    private func scheduleTreeAutoFit(reason: String) {
        guard UserPreferences.shared.snapshot.autoFitColumnsOnNavigate else { return }
        autoFitTask?.cancel()
        autoFitTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled, UserPreferences.shared.snapshot.autoFitColumnsOnNavigate else { return }
            let rows = model.rows
            guard !rows.isEmpty else { return }
            guard !layout.isColumnReorderActive else { return }
            let files = rows.map(\.file)
            let extras = rows.map { nameExtraWidth(forDepth: $0.depth) }
            log.debug("[AutoFit] tree fit panel=\(panelSide) reason=\(reason) rows=\(rows.count)")
            ColumnAutoFitter.autoFitAll(layout: layout, files: files, nameExtraWidths: extras)
        }
    }

    private func nameExtraWidth(forDepth depth: Int) -> CGFloat {
        CGFloat(depth) * 16 + 20
    }

    // MARK: - Background
    private var treeBackground: some View {
        ZebraBackgroundFill(
            startIndex: 0,
            isActivePanel: appState.focusedPanel == panelSide,
            rowHeight: FilePanelStyle.rowHeight
        )
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var panelBackgroundMenu: some View {
        let currentPath = appState.pathURL(for: panelSide) ?? URL(fileURLWithPath: "/")
        PanelBackgroundContextMenu(
            panelSide: panelSide,
            currentPath: currentPath,
            canGoBack: appState.selectionsHistory.canGoBack,
            canGoForward: appState.selectionsHistory.canGoForward,
            hasMarkedDirectories: appState.markedCustomFiles(for: panelSide).contains { $0.isDirectory },
            sortKey: appState.sortKey,
            onAction: { action in CntMenuCoord.shared.handlePanelBackgroundAction(action, for: panelSide, appState: appState) }
        )
    }
}
