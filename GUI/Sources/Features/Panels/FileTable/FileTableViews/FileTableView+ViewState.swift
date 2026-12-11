//
//  FileTableView+ViewState.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 06.04.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import Foundation
import SwiftUI

extension FileTableView {
    // MARK: - View State
    var currentPanelPath: String {
        appState.path(for: panelSide)
    }

    var isMenuTracking: Bool {
        activeMenuTrackingCount > 0
    }

    // MARK: - View Composition
    var contentView: some View {
        ZStack {
            VStack(spacing: 0) {
                ParentNavigationStripPanel(
                    panelSide: panelSide,
                    isHighlighted: isParentStripHighlighted,
                    showsSortMenu: !TableHeaderStyle.showsColumnHeaders,
                    showsColumnOptions: true,
                    onSelect: { file in
                        isParentStripHighlighted = true
                        selectedID = nil
                        onSelect(file)
                    },
                    onActivate: { file in
                        isParentStripHighlighted = false
                        onDoubleClick(file)
                    }
                )
                mainScrollView
            }

            AppKitDropView(
                panelSide: panelSide,
                appState: appState,
                dragDropManager: dragDropManager
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            DragOverlayView(panelSide: panelSide, scrollView: nativeScrollView, rows: { [rowState] in rowState.rows }) { file, modifiers in
                onSelect(file)
                appState.handleClickWithModifiers(on: file, modifiers: modifiers)
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showSpinner {
                spinnerView
            }
        }
    }

    var spinnerView: some View {
        ProgressView()
            .controlSize(.large)
            .scaleEffect(1.8)
            .tint(Color(nsColor: .systemBlue).opacity(0.42))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    var styledContentView: some View {
        contentView
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.leading, 3)
            .padding(.trailing, ScrollBarConfig.trailingPadding)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(panelBorder)
            .contentShape(Rectangle())
            .animation(nil as Animation?, value: isFocused)
            .animation(nil as Animation?, value: selectedID)
            .animation(nil as Animation?, value: filesVersion)
            .transaction { transaction in
                transaction.disablesAnimations = true
            }
            .focusable(true)
            .focusEffectDisabled()
            .onGeometryChange(
                for: CGFloat.self,
                of: { geometry in geometry.size.height }
            ) { newHeight in
                viewHeight = newHeight
                let visibleCount = max(1, Int(floor(newHeight / FilePanelStyle.rowHeight)))
                AutoFitScheduler.shared.updateVisibleRows(first: firstVisibleRow, count: visibleCount, panel: panelSide)
            }
            .onChange(of: layout.containerWidth) { _, newWidth in
                handleContainerWidthChange(newWidth)
            }
            .onChange(of: filesVersion) { _, newValue in
                handleFilesVersionChange(newValue)
            }
            .onChange(of: appState[panel: panelSide].filterQuery) { _, _ in
                recomputeSortedCache()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
                handleMenuTrackingBegan()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
                handleMenuTrackingEnded()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                handleAppDidBecomeActive()
            }
            .onReceive(NotificationCenter.default.publisher(for: .mainWindowDidRestore)) { _ in
                handleMainWindowDidRestore()
            }
            .onChange(of: appState.sortKey) { _, newValue in
                handleSortChange(newValue)
            }
            .onChange(of: appState.bSortAscending) { _, newValue in
                handleSortChange(newValue)
            }
            .onChange(of: appState.excludeDirectoriesFromSorting) { _, newValue in
                handleSortChange(newValue)
            }
            .onChange(of: appState.directoryNameAscending) { _, newValue in
                handleSortChange(newValue)
            }
            .onChange(of: selectedID) { _, newValue in
                handleSelectionChange(newValue)
            }
            .onChange(of: selectedFileIDFromState) { _, newValue in
                syncSelectionFromState(newValue)
            }
            .onChange(of: isLoading) { _, loading in
                handleLoadingChange(loading)
            }
            .onKeyPress(.upArrow, action: handleUpArrow)
            .onKeyPress(.downArrow, action: handleDownArrow)
            .onKeyPress(.pageUp, action: handlePageUp)
            .onKeyPress(.pageDown, action: handlePageDown)
            .onKeyPress(.home, action: handleHome)
            .onKeyPress(.end, action: handleEnd)
            .onKeyPress(.escape, action: handleEscape)
            .onReceive(jumpToFirstPublisher, perform: handleJumpToFirst)
            .onReceive(jumpToLastPublisher, perform: handleJumpToLast)
            .onDisappear {
                activationRefreshTask?.cancel()
                activationRefreshTask = nil
                spinnerTask?.cancel()
                sortTask?.cancel()
                sortTask = nil
                rowState.rows = []
                rowState.indexByID = [:]
                if appState.navigationCallbacks[panelSide]?.ownerID == navigationCallbackID {
                    appState.navigationCallbacks[panelSide] = nil
                }
                deferredFilesVersion = nil
                activeMenuTrackingCount = 0
            }
    }
}
