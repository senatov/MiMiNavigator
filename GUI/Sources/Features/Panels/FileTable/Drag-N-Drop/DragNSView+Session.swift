// DragNSView+Session.swift
// MiMiNavigator
//
// Copyright © 2026 Senatov. All rights reserved.
// Description: NSDraggingSession lifecycle for list and grid sources.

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

    // MARK: - Track Hover
    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        guard let dragDropManager, let appState, let window else { return }
        let cursorScreenPoint = currentMouseScreenPoint(fallback: screenPoint)
        guard DragDestinationWindowResolver.isWindowTopmost(window, at: cursorScreenPoint) else {
            dragDropManager.setDropTarget(nil)
            updateToParentContact(false, session: session)
            return
        }
        let target = dragDropManager.target(at: window.convertPoint(fromScreen: cursorScreenPoint), in: window, appState: appState)
        dragDropManager.setDropTarget(target)
        updateToParentContact(target?.isParent == true, session: session)
    }

    // MARK: - Finish Session
    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        session.animatesToStartingPositionsOnCancelOrFail = false
        // Only a destination callback can accept a transfer. An empty operation also means Escape.
        dragDropManager?.endDrag()
        resetDragState()
        remoteDragPromises = []
    }
}
