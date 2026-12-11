// FileTableView+Subviews.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 04.02.2026.
// Copyright © 2024-2026 Senatov. All rights reserved.
// Description: View components for FileTableView — scroll area, jump buttons, panel border

import AppKit
import SwiftUI

// MARK: - Subviews
extension FileTableView {
    private var bottomScrollInset: CGFloat { 4 }

    private var onePixel: CGFloat {
        1.0 / (NSScreen.main?.backingScaleFactor ?? 2.0)
    }

    var mainScrollView: some View {
        ScrollViewReader { proxy in
            PanelScrollView(hasScrollableContent: hasScrollableRows, onCapture: { nativeScrollView = $0 }) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        tableRowsSection
                    } header: {
                        if TableHeaderStyle.showsColumnHeaders {
                            TableHeaderView(panelSide: panelSide, layout: layout, isFocused: isFocused)
                        }
                    }
                }
                .scrollTargetLayout()

                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: emptyAreaHeight)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: clearSelectionFromEmptyArea)

                // 1px breathing room inside scroll content so the bottom selection border isn't clipped.
                Color.clear
                    .frame(height: onePixel)
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width in
                layout.containerWidth = width
            }
            .background(scrollBackgroundLayer)
            .scrollDisabled(!hasScrollableRows)
            .scrollClipDisabled()
            // Jump-to-edge buttons (aligned with scrollbar)
            .overlay(alignment: .trailing) {
                jumpButtonsOverlay
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: bottomScrollInset)
            }
            .contextMenu { panelBackgroundMenu }
            .onChange(of: scrollAnchorID) { _, newID in
                guard let id = newID else { return }
                proxy.scrollTo(id)
            }
            .onScrollGeometryChange(for: Int.self) { geometry in
                max(0, Int((geometry.contentOffset.y - TableHeaderStyle.visibleHeight) / FilePanelStyle.rowHeight))
            } action: { _, newStart in
                let screen = max(1, visibleRowCount)
                let windowAnchor = (newStart / screen) * screen
                if firstVisibleRow != windowAnchor { firstVisibleRow = windowAnchor }
                AutoFitScheduler.shared.updateVisibleRows(first: newStart, count: visibleRowCount, panel: panelSide)
            }
        }
    }

    // MARK: - Table Rows
    private var tableRowsSection: some View {
        let count = sortedRows.count
        let isVirtualized = count >= LargeDirectoryPolicy.largeEntryCount
        let range = isVirtualized ? visibleWindow : 0..<count
        // A slice would keep the entire directory alive in SwiftUI’s row graph.
        return FileTableRowsView(
            rows: isVirtualized ? Array(sortedRows[range]) : sortedRows,
            firstRow: range.lowerBound,
            trailingRows: count - range.upperBound,
            isVirtualized: isVirtualized,
            selectedDisplayIndex: selectedID.flatMap { cachedIndexByID[$0] },
            selectedID: $selectedID,
            panelSide: panelSide,
            layout: layout,
            onSelect: onSelect,
            onDoubleClick: onDoubleClick
        )
    }

    // MARK: - Scroll Background (Zebra)

    private var emptyAreaHeight: CGFloat {
        let rowsHeight = CGFloat(sortedRows.count) * FilePanelStyle.rowHeight
        return max(viewHeight - ParentEntryStripView.rowHeight - TableHeaderStyle.visibleHeight - rowsHeight - onePixel - bottomScrollInset, 0)
    }

    private var hasScrollableRows: Bool {
        let availableHeight = viewHeight - ParentEntryStripView.rowHeight - TableHeaderStyle.visibleHeight - bottomScrollInset - onePixel
        return CGFloat(sortedRows.count) * FilePanelStyle.rowHeight > max(availableHeight, 0)
    }

    private func clearSelectionFromEmptyArea() {
        appState.focusedPanel = panelSide
        appState.unmarkAll(on: panelSide)
        selectedID = nil
        isParentStripHighlighted = false
        log.debug("[Selection] cleared from empty panel area side=\(panelSide)")
    }

    private var scrollBackgroundLayer: some View {
        ZStack {
            scrollZebraBackground
            Color.clear
                .contentShape(Rectangle())
                .gesture(emptyAreaTapGesture, including: .gesture)
        }
    }

    private var scrollZebraBackground: some View {
        ZebraBackgroundFill(
            startIndex: 0,
            isActivePanel: appState.focusedPanel == panelSide,
            rowHeight: FilePanelStyle.rowHeight
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var emptyAreaTapGesture: some Gesture {
        ExclusiveGesture(
            TapGesture(count: 2),
            TapGesture(count: 1)
        )
        .onEnded { gesture in
            switch gesture {
                case .first:
                    appState.unmarkAll(on: panelSide)
                    selectedID = nil
                case .second:
                    appState.unmarkAll(on: panelSide)
                    selectedID = nil
            }
        }
    }

    // MARK: - Jump Buttons

    /// Glass-style jump-to-edge buttons — delegated to ScrollBar/ScrollBarJumpButtons.
    @ViewBuilder
    private var jumpButtonsOverlay: some View {
        ScrollBarJumpButtons(panelSide: panelSide, rowCount: sortedRows.count)
    }

    @ViewBuilder
    var panelBackgroundMenu: some View {
        let currentPath = appState.pathURL(for: panelSide) ?? URL(fileURLWithPath: "/")
        let hasMarkedDirs = appState.markedCustomFiles(for: panelSide).contains { $0.isDirectory }
        let optionHeld = NSEvent.modifierFlags.contains(.option)
        PanelBackgroundContextMenu(
            panelSide: panelSide,
            currentPath: currentPath,
            canGoBack: appState.selectionsHistory.canGoBack,
            canGoForward: appState.selectionsHistory.canGoForward,
            hasMarkedDirectories: hasMarkedDirs,
            isOptionHeld: optionHeld,
            sortKey: appState.sortKey,
            onAction: handlePanelBackgroundAction
        )
    }

    var panelBorder: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(
                isPanelDropTargeted
                    ? Color.accentColor.opacity(0.8)
                    : Color.clear,
                lineWidth: isPanelDropTargeted ? 2 : 1
            )
            .allowsHitTesting(false)
    }

}

extension View {
    @ViewBuilder
    fileprivate func panelScrollIndicators(isFocused _: Bool) -> some View {
        self
    }
}
