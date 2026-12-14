// DragNSView+Session.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: NSDraggingSession lifecycle for the list-mode drag source.

import AppKit

// MARK: - Drag Session
extension DragNSView {
    func configureDraggingSession(_ session: NSDraggingSession) {
        session.animatesToStartingPositionsOnCancelOrFail = false
        session.draggingFormation = cachedSelection.count > 1 ? .stack : .default
        log.debug("[DragNSView] drag session configured formation=\(session.draggingFormation.rawValue)")
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        switch context {
            case .outsideApplication:
                return dragContainsAppManagedNetworkMount || isVirtualDrag ? [.copy] : [.copy, .move]
            case .withinApplication:
                return [.move]
            @unknown default:
                return [.copy]
        }
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool {
        false
    }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        guard let dragDropManager, let appState, let window else { return }
        let cursorScreenPoint = currentMouseScreenPoint(fallback: screenPoint)
        guard DragDestinationWindowResolver.isWindowTopmost(window, at: cursorScreenPoint) else {
            dragDropManager.setDropTarget(nil)
            return
        }
        let dropContext = resolveDropContext(
            screenPoint: cursorScreenPoint,
            window: window,
            appState: appState,
            dragDropManager: dragDropManager
        )
        logDragMove(hoverSide: dropContext.side, targetURL: dropContext.target)
        dragDropManager.setDropTarget(dropContext.target)
        dragDropManager.setDropDestinationOverride(dropContext.isToParent ? dropContext.target : nil)
        updateToParentContact(dropContext.isToParent, session: session)
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        session.animatesToStartingPositionsOnCancelOrFail = false
        defer { resetDragState(); remoteDragPromises = [] }
        if handleExternalDragEnd(screenPoint: screenPoint, operation: operation) { return }
        handleInternalDragEnd(screenPoint: screenPoint)
    }

    private func shouldIgnoreInternalDrop(
        from sourceSide: FavPanelSide,
        to destinationSide: FavPanelSide,
        targetURL: URL?,
        screenPoint: NSPoint,
        window: NSWindow
    ) -> Bool {
        guard sourceSide == destinationSide else { return false }
        guard targetURL == nil else { return false }
        return isDropNearDragStart(screenPoint: screenPoint, window: window)
            || isDropInsideSourcePanel(screenPoint: screenPoint, window: window)
    }

    private func isDropNearDragStart(screenPoint: NSPoint, window: NSWindow) -> Bool {
        guard let startWindowPoint = dragState.startPoint else { return false }
        let endWindowPoint = window.convertPoint(fromScreen: screenPoint)
        let distance = hypot(endWindowPoint.x - startWindowPoint.x, endWindowPoint.y - startWindowPoint.y)
        return distance <= DragNSViewUI.samePanelDropReturnTolerance
    }

    private func isDropInsideSourcePanel(screenPoint: NSPoint, window: NSWindow) -> Bool {
        let endWindowPoint = window.convertPoint(fromScreen: screenPoint)
        let panelFrame = panelFrameInWindowCoordinates()
        return panelFrame.contains(endWindowPoint)
    }

    func handleExternalDragEnd(screenPoint: NSPoint, operation: NSDragOperation) -> Bool {
        guard operation != [] else { return false }

        dragDropManager?.endDrag()
        log.debug("[DragNSView] drag ended externally op=\(operation.rawValue)")
        return true
    }

    func handleInternalDragEnd(screenPoint: NSPoint) {
        guard let dragDropManager, let appState, let panelSide, let window else {
            dragDropManager?.endDrag()
            log.debug("[DragNSView] drag ended op=0, no window context")
            return
        }
        if dragDropManager.pendingOperation != nil || dragDropManager.showConfirmationDialog {
            dragDropManager.endDrag()
            log.debug("[DragNSView] internal drop already handled by SwiftUI destination")
            return
        }
        let cursorScreenPoint = currentMouseScreenPoint(fallback: screenPoint)
        guard DragDestinationWindowResolver.isWindowTopmost(window, at: cursorScreenPoint) else {
            dragDropManager.endDrag()
            log.info("[DragNSView] internal drop ignored: MiMiNavigator is obscured at release point")
            return
        }

        let files = dragDropManager.draggedFiles
        guard !files.isEmpty else {
            dragDropManager.endDrag()
            log.debug("[DragNSView] drag ended op=0, draggedFiles is empty")
            return
        }
        let dropContext = resolveDropContext(
            screenPoint: cursorScreenPoint,
            window: window,
            appState: appState,
            dragDropManager: dragDropManager
        )
        let dropSide = dropContext.side
        let targetURL = DragDropTargetResolver.releaseTarget(
            registeredParent: dragDropManager.dropDestinationOverride,
            liveTarget: dropContext.target
        )

        if shouldIgnoreInternalDrop(
            from: panelSide,
            to: dropSide,
            targetURL: targetURL,
            screenPoint: screenPoint,
            window: window
        ) {
            dragDropManager.endDrag()
            log.info("[DragNSView] internal drop ignored: returned to origin panel without valid target")
            return
        }

        let destination = resolveDropDestination(side: dropSide, targetURL: targetURL, appState: appState)
        log.info(
            "[DragNSView] internal drop: \(files.count) file(s) → \(dropSide) "
                + "(\(destination.lastPathComponent)) target=\(targetURL != nil) toParent=\(dropContext.isToParent)"
        )

        dragDropManager.prepareTransfer(files: files, to: destination, from: panelSide)
    }

    private func resolveDropDestination(side: FavPanelSide, targetURL: URL?, appState: AppState) -> URL {
        guard let targetURL else { return appState.url(for: side) }
        return appState.remoteURL(for: targetURL.path, on: side) ?? targetURL
    }
}
