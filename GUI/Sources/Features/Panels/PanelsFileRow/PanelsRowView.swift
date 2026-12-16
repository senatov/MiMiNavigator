// PanelsRowView.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 21.10.2025.
// Copyright © 2025-2026 Senatov. All rights reserved.
// Description: Horizontal layout of left panel + divider + right panel

import FileModelKit
import SwiftUI

// MARK: - PanelsRowView
/// Arranges two FilePanelViews side by side with a draggable divider between them.
/// Delegates all divider logic to PanelDividerView.
struct PanelsRowView: View {
    @Environment(AppState.self) var appState
    @Environment(DragDropManager.self) var dragDropManager
    @Binding var leftPanelWidth: CGFloat
    let containerWidth: CGFloat
    let containerHeight: CGFloat

    @State private var divider = DividerDragState()

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .center) {
            HStack(spacing: 0) {
                makeLeftPanel()
                PanelDividerView(
                    leftPanelWidth: $leftPanelWidth,
                    divider: $divider,
                    containerWidth: containerWidth,
                    containerHeight: containerHeight
                )
                makeRightPanel()
            }
            .animation(nil, value: leftPanelWidth)
            .transaction { tx in
                if divider.isDragging {
                    tx.disablesAnimations = true
                    tx.animation = nil
                }
            }
            // Preview divider (doesn't trigger layout during drag)
            if let previewX = divider.dragPreviewLeft {
                Rectangle()
                    .fill(ColorThemeStore.shared.activeTheme.dividerActiveColor)
                    .frame(width: PanelDividerMetrics.activeWidth, height: containerHeight)
                    .position(x: previewX, y: containerHeight / 2)
                    .allowsHitTesting(false)
            }
            AppKitDropView(appState: appState, dragDropManager: dragDropManager)
            .frame(width: containerWidth, height: containerHeight)
        }
        .overlay(alignment: .topLeading) {
            Color.clear
                .frame(width: NoticeHistoryButton.size, height: NoticeHistoryButton.size)
                .anchorPreference(key: NoticeHistoryButtonAnchor.self, value: .center) { $0 }
                .allowsHitTesting(false)
                .position(
                    x: leftPanelWidth + PanelDividerMetrics.hitAreaWidth / 2,
                    y: NoticeHistoryButton.size / 2 - 3
                )
        }
    }

    // MARK: - Left Panel

    private func makeLeftPanel() -> some View {
        FilePanelView(
            selectedSide: .left,
            containerWidth: containerWidth,
            leftPanelWidth: $leftPanelWidth,
            appState: appState
        )
        .id("panel-left")
        .disabled(FileShelf.shared.presented == .left)
        .accessibilityHidden(FileShelf.shared.presented == .left)
        .overlay {
            if FileShelf.shared.presented == .left { ShelfBrowser(panel: .left) }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            appState.focusedPanel = .left
            log.debug("[PanelsRow] Focus → left")
        }
        .zIndex(0)
        .animation(nil, value: leftPanelWidth)
    }

    // MARK: - Right Panel

    private func makeRightPanel() -> some View {
        FilePanelView(
            selectedSide: .right,
            containerWidth: containerWidth,
            leftPanelWidth: $leftPanelWidth,
            appState: appState
        )
        .id("panel-right")
        .disabled(FileShelf.shared.presented == .right)
        .accessibilityHidden(FileShelf.shared.presented == .right)
        .overlay {
            if FileShelf.shared.presented == .right { ShelfBrowser(panel: .right) }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            appState.focusedPanel = .right
            log.debug("[PanelsRow] Focus → right")
        }
        .zIndex(0)
        .animation(nil, value: leftPanelWidth)
    }
}
