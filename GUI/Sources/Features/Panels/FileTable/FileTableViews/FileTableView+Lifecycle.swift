//
//  FileTableView+Lifecycle.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 06.04.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import AppKit
import FileModelKit
import Foundation

extension FileTableView {
    // MARK: - Lifecycle and Change Handling
    func onAppear() {
        log.debug("[FileTableView] appear panel=\(panelSide) files=\(files.count)")
        log.debug("[Columns] panel=\(panelSide) column count=\(layout.columns.count)")
        recomputeSortedCache()
        if !files.isEmpty { AutoFitScheduler.shared.schedulePresentationFit(panel: panelSide, appState: appState) }
        registerNavigationCallbacks()
        navigationScrollPending = true
        scrollToSelectionFromState()
    }

    func handleMenuTrackingBegan() {
        activeMenuTrackingCount += 1
        log.debug("[FileTableView] menu tracking began panel=\(panelSide) depth=\(activeMenuTrackingCount)")
    }

    func handleMenuTrackingEnded() {
        activeMenuTrackingCount = max(0, activeMenuTrackingCount - 1)
        log.debug("[FileTableView] menu tracking ended panel=\(panelSide) depth=\(activeMenuTrackingCount)")

        guard activeMenuTrackingCount == 0, let deferredVersion = deferredFilesVersion else {
            return
        }

        deferredFilesVersion = nil
        log.info("[FileTableView] applying deferred filesVersion panel=\(panelSide) version=\(deferredVersion)")
        recomputeSortedCache()
        scheduleAutoFitIfNeeded()
    }

    func handleSelectionChange(_ newID: CustomFile.ID?) {
        if newID != nil {
            isParentStripHighlighted = false
        }
        updateSelectedIndex(for: newID)
    }

    func syncSelectionFromState(_ newID: CustomFile.ID?) {
        if selectedID != newID {
            selectedID = newID
            navigationScrollPending = true
        }
        scrollToSelectionFromState()
    }

    // MARK: - Restore selection after navigation
    func scrollToSelectionFromState() {
        // Only scroll on explicit navigation, not on background refresh.
        // Background refreshes fire scrollToSelectionFromState every 3s via publish cycle,
        // which yanks the user back to the selected row mid-scroll on long directories.
        guard navigationScrollPending else { return }
        selectionScrollTask?.cancel()
        selectionScrollTask = nil
        // The pending snapshot will retry with the destination directory's row indices.
        guard sortTask == nil else { return }
        navigationScrollPending = false
        guard let selectedID = selectedFileIDFromState else { return }
        selectionScrollTask = Task { @MainActor in
            for attempt in 1...5 {
                do { try await Task.sleep(for: .milliseconds(attempt * 50)) } catch { return }
                guard selectedFileIDFromState == selectedID else { return }
                guard let index = cachedIndexByID[selectedID] else { return }
                if let scrollView = nativeScrollView {
                    scrollNativeScrollView(scrollView, toRow: index)
                    log.debug("[FileTableView] native scroll to selection panel=\(panelSide) row=\(index) attempt=\(attempt) id=\(selectedID)")
                    return
                }
                log.debug("[FileTableView] native scroll missing panel=\(panelSide) attempt=\(attempt) id=\(selectedID)")
            }
            scrollAnchorID = nil
            scrollAnchorID = selectedID
        }
    }

    func scrollNativeScrollView(_ scrollView: NSScrollView, toRow index: Int) {
        let rowHeight = FilePanelStyle.rowHeight
        let clipView = scrollView.contentView
        let visibleHeight = clipView.bounds.height
        let documentHeight = scrollView.documentView?.bounds.height ?? 0
        let headerHeight = TableHeaderStyle.visibleHeight
        let rowTop = headerHeight + FileTableRowsView.topInset + CGFloat(index) * rowHeight
        let rowBottom = rowTop + rowHeight
        let currentY = clipView.bounds.minY
        let visibleTop = currentY + headerHeight
        let visibleBottom = currentY + visibleHeight - 4
        let maxY = max(0, documentHeight - visibleHeight)
        let targetY: CGFloat
        if rowTop < visibleTop {
            targetY = rowTop - headerHeight
        } else if rowBottom > visibleBottom {
            targetY = rowBottom - visibleHeight + 4
        } else {
            return
        }
        let clampedY = min(max(0, targetY), maxY)
        clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: clampedY))
        scrollView.reflectScrolledClipView(clipView)
    }

    func handleLoadingChange(_ loading: Bool) {
        spinnerTask?.cancel()
        AutoFitScheduler.shared.setLoading(loading, panel: panelSide, appState: appState)

        if loading {
            showSpinner = true
        } else {
            showSpinner = false
        }
    }

    func handleAppDidBecomeActive() {
        guard !appState.isTerminating else {
            log.info("[FileTableView] app-activation refresh skipped panel=\(panelSide) — app is terminating")
            return
        }
        guard !isMenuTracking else {
            log.debug("[FileTableView] app-activation refresh skipped panel=\(panelSide) while menu is open")
            return
        }
        guard !isLoading else {
            log.debug("[FileTableView] app-activation refresh skipped panel=\(panelSide) while loading")
            return
        }
        guard !currentPanelPath.isEmpty else { return }

        activationRefreshTask?.cancel()
        let path = currentPanelPath
        activationRefreshTask = Task {
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            guard !Task.isCancelled, !appState.isTerminating, !isMenuTracking, !isLoading,
                  PathUtils.areEqual(currentPanelPath, path) else { return }
            await appState.scanner.refreshAfterActivation(for: panelSide, path: path)
        }
    }

    func handleMainWindowDidRestore() {
        log.info("[FileTableView] window restored — rebuilding panel=\(panelSide) files=\(files.count)")
        recomputeSortedCache()
        AutoFitScheduler.shared.schedulePresentationFit(panel: panelSide, appState: appState)
        navigationScrollPending = true
        nativeScrollView?.documentView?.needsLayout = true
        nativeScrollView?.documentView?.needsDisplay = true
        nativeScrollView?.contentView.needsDisplay = true
        nativeScrollView?.layoutSubtreeIfNeeded()
        scrollToSelectionFromState()
    }

    func handleFilesVersionChange(_ newValue: Int) {
        log.debug(
            "[FileTableView] filesVersion changed panel=\(panelSide) new=\(filesVersion) files=\(files.count) menuTracking=\(isMenuTracking)"
        )

        if isMenuTracking {
            deferredFilesVersion = newValue
            log.info("[FileTableView] deferring filesVersion update panel=\(panelSide) version=\(newValue) while menu is open")
            return
        }

        recomputeSortedCache()
        scheduleAutoFitIfNeeded()
    }

}

extension Notification.Name {
    static let mainWindowDidRestore = Notification.Name("MiMi.mainWindowDidRestore")
}
