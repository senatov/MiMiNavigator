// DuoFilePanelView.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 26.10.2025.
// Copyright © 2025-2026 Senatov. All rights reserved.
// Description: Main dual-panel file manager view with fixed initial split position

import AppKit
import FileModelKit
import SwiftUI

struct DuoFilePanelView: View {
    // MARK: - Environment & State
    @Environment(AppState.self) var appState
    @Binding var isFinderSidebarVisible: Bool
    private var tabFont = TabFontPreference()
    @State private var toolbarStore = ToolbarStore.shared  // tracks menuBarVisible changes
    @State private var previewStore = PreviewPaneStore.shared
    @State private var leftPanelWidth: CGFloat = 0
    @State private var isInitialized = false
    @State private var lastContainerWidth: CGFloat = 0
    @State private var windowContentWidth: CGFloat = 0
    @State private var pendingContainerWidth: CGFloat = 0
    @State private var isGeometryUpdateScheduled = false
    @State private var keyboardHandler: DuoFilePanelKeyboardHandler?

    // MARK: - Constants
    private enum Layout {
        static let defaultBackingScale: CGFloat = 2.0
        static let finderSidebarWidth: CGFloat = 220
        static let finderSidebarHiddenOffset: CGFloat = -18
        static let finderSidebarAnimation = Animation.interactiveSpring(response: 0.28, dampingFraction: 0.92, blendDuration: 0)
        static let previewAnimation = Animation.easeInOut(duration: 0.16)
        static let previewDividerGap: CGFloat = 6
    }
    // MARK: - Body
    var body: some View {
        VStack(spacing: 0) {
            if toolbarStore.menuBarVisible {
                DuoPanelTopMenuBarSection(isFinderSidebarVisible: $isFinderSidebarVisible)
            }

            geometrySection

            DuoPanelBottomToolbarSection(
                onRename: { actions.performRename() },
                onBackup: { actions.performBackup() },
                onEdit: { actions.performEdit() },
                onCopy: { actions.performCopy() },
                onMove: { actions.performMove() },
                onNewFolder: { actions.performNewFolder() },
                onDelete: { actions.performDelete() },
                onExit: { actions.performExit() }
            )
        }
        .overlayPreferenceValue(VolumesMenuPreference.self) { menu in
            if let menu { VolumesMenuOverlay(menu: menu) }
        }
        .onAppear(perform: onAppear)
        .onDisappear(perform: onDisappear)
        .onChange(of: leftPanelWidth) { _, newValue in
            guard newValue > 0, isInitialized else { return }
            MiMiDefaults.shared.set(newValue, forKey: "leftPanelWidth")
            MiMiDefaults.shared.set(savedLeftPanelRatio(for: newValue, containerWidth: lastContainerWidth), forKey: "leftPanelWidthRatio")
        }
        .toolbar {
            AppBuildInfo.toolBarItem(dividerOffset: dividerOffset)
                .sharedBackgroundVisibility(.hidden)
        }
    }

    // MARK: - Titlebar Divider Alignment
    private var dividerOffset: CGFloat {
        guard windowContentWidth > 0, leftPanelWidth > 0 else { return 0 }
        let sidebarWidth = isFinderSidebarVisible ? Layout.finderSidebarWidth : 0
        let dividerCenter = sidebarWidth + leftPanelWidth + PanelDividerMetrics.hitAreaWidth / 2
        return dividerCenter - windowContentWidth / 2
    }

    private var geometrySection: some View {
        GeometryReader { geometry in
            let panelWidth = panelsContainerWidth(for: geometry.size.width)
            let font = tabFont.font
            let tabsHeight = TabAppearance.compactTabHeight(for: font) + 4
            let panelsHeight = max(geometry.size.height - tabsHeight, 0)
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    finderSidebar(height: geometry.size.height)
                    if leftPanelWidth > 0, panelWidth > 0 {
                        VStack(spacing: 0) {
                            DuoPanelFilePanelsSection(
                                leftPanelWidth: $leftPanelWidth,
                                containerWidth: panelWidth,
                                containerHeight: panelsHeight
                            )
                            DuoPanelTabsSection(
                                font: font,
                                leftPanelWidth: leftPanelWidth,
                                containerWidth: panelWidth,
                                height: tabsHeight
                            )
                        }
                        .frame(width: panelWidth, height: geometry.size.height)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
                if previewStore.isVisible, leftPanelWidth > 0, panelWidth > 0 {
                    previewOverlay(containerWidth: panelWidth, height: geometry.size.height)
                }
                Color.clear
                    .onAppear {
                        windowContentWidth = geometry.size.width
                        toolbarStore.windowWidth = geometry.size.width
                        scheduleGeometryWidthUpdate(panelWidth)
                    }
                    .onChange(of: geometry.size.width) { _, newWidth in
                        windowContentWidth = newWidth
                        toolbarStore.windowWidth = newWidth
                        scheduleGeometryWidthUpdate(panelsContainerWidth(for: newWidth))
                    }
                    .onChange(of: isFinderSidebarVisible) { _, isVisible in
                        scheduleGeometryWidthUpdate(panelsContainerWidth(for: geometry.size.width))
                        scheduleFinderSidebarAutoFit(isVisible: isVisible)
                    }
                    .allowsHitTesting(false)
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Layout.finderSidebarAnimation, value: isFinderSidebarVisible)
        .animation(Layout.previewAnimation, value: previewStore.isVisible)
    }

    // MARK: - Finder Sidebar
    private func finderSidebar(height: CGFloat) -> some View {
        FinderSidebarView(appState: appState)
            .frame(width: Layout.finderSidebarWidth, height: height)
            .opacity(isFinderSidebarVisible ? 1 : 0)
            .offset(x: isFinderSidebarVisible ? 0 : Layout.finderSidebarHiddenOffset)
            .frame(width: isFinderSidebarVisible ? Layout.finderSidebarWidth : 0, height: height, alignment: .leading)
            .clipped()
            .allowsHitTesting(isFinderSidebarVisible)
    }

    // MARK: - Panels Width
    private func panelsContainerWidth(for totalWidth: CGFloat) -> CGFloat {
        let sidebarWidth = isFinderSidebarVisible ? Layout.finderSidebarWidth : 0
        return max(totalWidth - sidebarWidth, 0)
    }

    private func scheduleGeometryWidthUpdate(_ width: CGFloat) {
        guard width > 0 else { return }

        pendingContainerWidth = width
        guard !isGeometryUpdateScheduled else { return }
        isGeometryUpdateScheduled = true

        DispatchQueue.main.async {
            let resolvedWidth = pendingContainerWidth
            pendingContainerWidth = 0
            isGeometryUpdateScheduled = false
            applyGeometryWidthUpdate(resolvedWidth)
        }
    }

    private func applyGeometryWidthUpdate(_ width: CGFloat) {
        guard width > 0 else { return }

        if !isInitialized {
            handleInitialLayout(containerWidth: width)
            return
        }

        handleResize(oldWidth: lastContainerWidth, newWidth: width)
    }

    private func onAppear() {
        log.debug("\(#function) DuoFilePanelView onAppear")
        appState.initialize()
        setupKeyboardHandler()
    }

    private func onDisappear() {
        log.debug("\(#function) DuoFilePanelView onDisappear")
        keyboardHandler?.unregister()
    }

    // MARK: - Finder Sidebar Autofit
    private func scheduleFinderSidebarAutoFit(isVisible: Bool) {
        let reason = isVisible ? "finderSidebarShow" : "finderSidebarHide"
        log.info("[AutoFit] finder sidebar changed visible=\(isVisible)")
        AutoFitScheduler.shared.scheduleSidebarLayoutFit(appState: appState, reason: reason)
    }

    private func handleInitialLayout(containerWidth: CGFloat) {
        guard containerWidth > 0 else { return }

        if !isInitialized {
            log.debug("\(#function) initializing with containerWidth=\(Int(containerWidth))")
            initializePanelWidth(containerWidth: containerWidth)
            lastContainerWidth = containerWidth
            isInitialized = true
            return
        }

        // Safety: if leftPanelWidth is still 0 after init, re-init
        if leftPanelWidth <= 0 {
            log.warning("\(#function) leftPanelWidth is 0 after init — re-initializing")
            initializePanelWidth(containerWidth: containerWidth)
            lastContainerWidth = containerWidth
        }

        if lastContainerWidth <= 0 {
            lastContainerWidth = containerWidth
        }
    }

    private func handleResize(oldWidth: CGFloat, newWidth: CGFloat) {
        guard isInitialized, newWidth > 0 else { return }

        let trackedOldWidth = lastContainerWidth > 0 ? lastContainerWidth : oldWidth
        guard trackedOldWidth > 0 else {
            lastContainerWidth = newWidth
            return
        }

        if abs(trackedOldWidth - newWidth) < 0.5 {
            lastContainerWidth = newWidth
            return
        }

        let oldAvailableWidth = availablePanelWidth(containerWidth: trackedOldWidth)
        let newAvailableWidth = availablePanelWidth(containerWidth: newWidth)
        guard oldAvailableWidth > 0, newAvailableWidth > 0 else {
            lastContainerWidth = newWidth
            return
        }

        let ratio = min(max(leftPanelWidth / oldAvailableWidth, 0), 1)
        let resizedWidth = calculateConstrainedWidth(
            proposed: newAvailableWidth * ratio,
            containerWidth: newWidth
        )

        log.debug("\(#function) \(Int(trackedOldWidth))→\(Int(newWidth)) ratio=\(String(format: "%.3f", ratio)) left=\(Int(resizedWidth))")

        if abs(leftPanelWidth - resizedWidth) >= 0.5 {
            leftPanelWidth = resizedWidth
        }
        lastContainerWidth = newWidth
    }

    private var screenScale: CGFloat {
        NSScreen.main?.backingScaleFactor ?? Layout.defaultBackingScale
    }

    private func availablePanelWidth(containerWidth: CGFloat) -> CGFloat {
        PanelDividerMetrics.availablePanelWidth(containerWidth: containerWidth)
    }

    private func savedLeftPanelRatio(for width: CGFloat, containerWidth: CGFloat) -> CGFloat {
        let availableWidth = availablePanelWidth(containerWidth: containerWidth)
        guard availableWidth > 0 else { return 0.5 }
        return min(max(width / availableWidth, 0), 1)
    }

    private func persistedLeftPanelRatio() -> CGFloat? {
        let savedRatio = MiMiDefaults.shared.double(forKey: "leftPanelWidthRatio")
        guard savedRatio > 0, savedRatio < 1 else { return nil }
        return CGFloat(savedRatio)
    }

    private func persistedLeftPanelWidth(containerWidth: CGFloat) -> CGFloat? {
        if let savedRatio = persistedLeftPanelRatio() {
            return availablePanelWidth(containerWidth: containerWidth) * savedRatio
        }

        let savedWidth = MiMiDefaults.shared.double(forKey: "leftPanelWidth")
        guard savedWidth > 0 else { return nil }
        return CGFloat(savedWidth)
    }

    private func defaultInitialPanelWidth(containerWidth: CGFloat) -> CGFloat {
        let halfCenter = (availablePanelWidth(containerWidth: containerWidth) / 2.0 * screenScale).rounded() / screenScale
        return halfCenter
    }

    // MARK: - Actions Helper
    private var actions: DuoFilePanelActions {
        DuoFilePanelActions(
            appState: appState,
            refreshBothPanels: { await appState.refreshPanels() }
        )
    }
}

// MARK: - Panel Width Management
extension DuoFilePanelView {
    private enum RecoveryKeys {
        static let emergencyDividerResetPending = "window.emergencyDividerResetPending"
    }

    private func initializePanelWidth(containerWidth: CGFloat) {
        log.debug("\(#function) containerWidth=\(Int(containerWidth))")
        guard containerWidth > 0 else {
            log.warning("\(#function) containerWidth is 0, deferring initialization")
            return
        }

        let emergencyResetPending = MiMiDefaults.shared.bool(forKey: RecoveryKeys.emergencyDividerResetPending)
        let proposed: CGFloat

        if emergencyResetPending {
            proposed = defaultInitialPanelWidth(containerWidth: containerWidth)
            MiMiDefaults.shared.removeObject(forKey: RecoveryKeys.emergencyDividerResetPending)
            log.warning("\(#function) emergency window recovery detected — resetting divider to 50/50")
        } else {
            proposed = persistedLeftPanelWidth(containerWidth: containerWidth) ?? defaultInitialPanelWidth(containerWidth: containerWidth)
        }

        if emergencyResetPending {
            log.info("\(#function) using emergency divider fallback: \(Int(proposed))")
        } else if persistedLeftPanelWidth(containerWidth: containerWidth) != nil {
            log.info("\(#function) restoring saved divider from MiMiDefaults: \(Int(proposed))")
        } else {
            log.info("\(#function) no saved divider, using 50/50: \(Int(proposed))")
        }

        let resolvedWidth = calculateConstrainedWidth(
            proposed: proposed,
            containerWidth: containerWidth
        )
        if abs(leftPanelWidth - resolvedWidth) >= 0.5 {
            leftPanelWidth = resolvedWidth
        }
        log.info("\(#function) → leftPanelWidth=\(Int(resolvedWidth))")
    }

    private func calculateConstrainedWidth(proposed: CGFloat, containerWidth: CGFloat) -> CGFloat {
        let snapped = (proposed * screenScale).rounded() / screenScale
        let result = PanelDividerMetrics.constrainedLeftWidth(snapped, containerWidth: containerWidth)
        log.debug("\(#function) proposed=\(Int(proposed)) container=\(Int(containerWidth)) → result=\(Int(result))")
        return result
    }
}

// MARK: - Keyboard Shortcuts
extension DuoFilePanelView {
    private func setupKeyboardHandler() {
        log.debug("\(#function)")
        let actions = actions
        let handler = DuoFilePanelKeyboardHandler(appState: appState)
        handler.onBackup = { actions.performBackup() }
        handler.onEdit = { actions.performEdit() }
        handler.onCopy = { actions.performCopy() }
        handler.onMove = { actions.performMove() }
        handler.onNewFolder = { actions.performNewFolder() }
        handler.onDelete = { actions.performDelete() }
        handler.onExit = { actions.performExit() }
        handler.onFindFiles = { [appState] in
            let panel = appState.focusedPanel
            let searchPath = appState.path(for: panel)
            let selectedFile = panel == .left ? appState.selectedLeftFile : appState.selectedRightFile
            FindFilesCoordinator.shared.toggle(
                searchPath: searchPath,
                selectedFile: selectedFile,
                appState: appState
            )
        }
        handler.onOpenSelected = { appState.openSelectedItem() }
        handler.onRefreshPanels = { appState.forceRefreshBothPanels() }
        handler.onToggleHiddenFiles = { appState.toggleShowHiddenFiles() }
        handler.onOpenSettings = {
            HotKeySettingsCoordinator.shared.showSettings()
        }
        handler.onRenameFile = { actions.performRename() }
        handler.onTogglePreview = { [appState] in
            PreviewPaneStore.shared.toggle(sourceSide: appState.focusedPanel)
        }
        handler.register()
        keyboardHandler = handler
        log.debug("\(#function) keyboard handler registered")
    }
}

// MARK: - Panel Preview Overlay
extension DuoFilePanelView {
    private func previewOverlay(containerWidth: CGFloat, height: CGFloat) -> some View {
        let side = previewStore.previewSide
        let width = side == .left
            ? max(leftPanelWidth - Layout.previewDividerGap, 0)
            : max(containerWidth - leftPanelWidth - PanelDividerMetrics.hitAreaWidth - Layout.previewDividerGap, 0)
        return HStack(spacing: 0) {
            if side == .right {
                Spacer()
                    .frame(width: leftPanelWidth + PanelDividerMetrics.hitAreaWidth + Layout.previewDividerGap)
                    .allowsHitTesting(false)
            }
            WorkspacePreviewPane(
                sourceSide: side.opposite,
                previewSide: side,
                close: { previewStore.isVisible = false },
                swapSide: {
                    previewStore.swapSide()
                    appState.focusedPanel = previewStore.previewSide.opposite
                }
            )
            .frame(width: width, height: height)
            .transition(.opacity)
            if side == .left {
                Spacer()
                    .frame(width: max(0, containerWidth - width))
                    .allowsHitTesting(false)
            }
        }
        .frame(width: containerWidth, height: height, alignment: .leading)
        .offset(x: isFinderSidebarVisible ? Layout.finderSidebarWidth : 0)
        .zIndex(20)
    }
}
