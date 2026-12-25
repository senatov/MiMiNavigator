// FilePanelView+ContentSections.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 24.05.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Display mode sections for FilePanelView.

import FileModelKit
import SwiftUI

// MARK: - File Panel Content Sections
extension FilePanelView {
    @ViewBuilder
    var contentSection: some View {
        if currentMode == .list {
            fileTableSection
        } else if currentMode == .thumbnail {
            thumbnailSection
        } else {
            treeSection
        }
    }

    var tableHeaderSection: some View {
        TableHeaderView(
            panelSide: viewModel.panelSide,
            layout: columnLayout,
            isFocused: appState.focusedPanel == viewModel.panelSide
        )
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width in
            columnLayout.containerWidth = width
        }
    }

    var thumbnailSection: some View {
        VStack(spacing: 0) {
            ThumbnailGridView(
                files: files,
                selectedID: selectedIDBinding.wrappedValue,
                panelSide: viewModel.panelSide,
                cellSize: viewModeStore.thumbSize(for: viewModel.panelSide),
                onSelect: { file in viewModel.select(file) },
                onDoubleClick: handleDoubleClick
            )
            .padding(.trailing, ScrollBarConfig.thumbnailAlignmentInset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.leading, 3)
        .padding(.trailing, ScrollBarConfig.trailingPadding)
        .modifier(panelDropTargetModifier)
        .onAppear(perform: registerThumbnailKeyboardCallbacks)
    }

    var treeSection: some View {
        VStack(spacing: 0) {
            if TableHeaderStyle.showsColumnHeaders { tableHeaderSection }
            DirectoryTreeView(
                files: files,
                selectedID: selectedIDBinding.wrappedValue,
                panelSide: viewModel.panelSide,
                layout: columnLayout,
                onSelect: { file in viewModel.select(file) },
                onDoubleClick: handleDoubleClick
            )
            .clipped()
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width in
                columnLayout.containerWidth = width
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.leading, 3)
        .padding(.trailing, ScrollBarConfig.trailingPadding)
        .clipped()
        .modifier(panelDropTargetModifier)
    }

    var fileTableSection: some View {
        // PanelFileTableSection already keys the table by side and path.
        PanelFileTableSection(
            selectedID: selectedIDBinding,
            panelSide: viewModel.panelSide,
            onSelect: { file in viewModel.select(file) },
            onDoubleClick: handleDoubleClick
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(panelDropTargetModifier)
    }

    var panelDropTargetModifier: DropTargetModifier {
        DropTargetModifier(
            isValidTarget: true,
            onDrop: handlePanelDrop,
            onTargetChange: { _ in }
        )
    }

    func handlePanelDrop(_ droppedFiles: [CustomFile]) -> Bool {
        guard !droppedFiles.isEmpty else { return false }
        let side = viewModel.panelSide
        let target = dragDropManager.dropTarget
        let destination = target?.side == side ? target?.url : nil
        return dragDropManager.prepareTransfer(
            files: droppedFiles,
            to: destination ?? appState.url(for: side),
            from: dragDropManager.dragSourcePanelSide
        )
    }

    // MARK: - Non-list Keyboard Navigation
    func registerThumbnailKeyboardCallbacks() {
        guard currentMode == .thumbnail else { return }
        appState.navigationCallbacks[viewModel.panelSide] = PanelNavigationCallbacks(
            moveUp: { [self] in selectRelative(-1) },
            moveDown: { [self] in selectRelative(1) },
            pageUp: { [self] in selectRelative(-20) },
            pageDown: { [self] in selectRelative(20) },
            jumpToFirst: { [self] in selectAtIndex(0, in: nonParentFiles) },
            jumpToLast: { [self] in
                let items = nonParentFiles
                selectAtIndex(items.count - 1, in: items)
            }
        )
        log.debug("[FilePanelView] registered non-list keyboard callbacks panel=\(viewModel.panelSide) mode=\(currentMode.rawValue)")
    }

    var nonParentFiles: [CustomFile] {
        files.filter { !$0.isParentEntry && $0.nameStr != ".." }
    }

    // MARK: - Move Thumbnail Selection
    func selectRelative(_ delta: Int) {
        let items = nonParentFiles
        let panel = viewModel.panelSide
        let selected = appState.panel(panel).selectedFile
        let index = items.firstIndex { $0.id == selected?.id }
        if delta < 0, (index ?? 0) == 0, appState.selectKeyboardParent(on: panel) { return }
        guard !items.isEmpty else { return }
        let target = index.map { max(0, min(items.count - 1, $0 + delta)) } ?? 0
        selectAtIndex(target, in: items)
    }

    // MARK: - Select Thumbnail
    func selectAtIndex(_ index: Int, in items: [CustomFile]) {
        guard items.indices.contains(index) else { return }
        viewModel.select(items[index])
        appState.setSelectedIndex(index + 1, for: viewModel.panelSide)
    }
}
