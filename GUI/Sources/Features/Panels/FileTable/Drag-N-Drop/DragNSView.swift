// DragNSView.swift
// Description: AppKit drag source — initiates NSDraggingSession for multi-file drag from list mode

import AppKit
import FileModelKit
import SwiftUI
// MARK: - DragNSView
@MainActor
final class DragNSView: NSView, NSDraggingSource {
    var panelSide: FavPanelSide?
    weak var dragDropManager: DragDropManager?
    weak var appState: AppState?
    weak var fileScrollView: NSScrollView?
    var displayedRows: [CustomFile] = []
    var gridFrames: [CustomFile.ID: CGRect]?
    var onMouseDownFile: ((CustomFile, ClickModifiers) -> Void)?
    var dragState = DragState(startPoint: nil, didStart: false, isResize: false)
    var cachedSelection: [CustomFile] = []
    var remoteDragPromises: [RemoteDragFilePromise] = []
    private var mouseMonitor: Any?
    private var dragMonitor: Any?
    private var mouseUpMonitor: Any?
    private var isToParentContact = false
    private var lastLoggedHoverSide: FavPanelSide?
    private var lastLoggedTargetPath: String?
    init(appState: AppState) {
        self.appState = appState
        super.init(frame: .zero)
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) not supported")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { installMonitors() } else { removeMonitors() }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { removeMonitors() }
    }

    // MARK: - Monitor Installation
    private func installMonitors() {
        removeMonitors()
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] event in
            self?.handleMouseDown(event)
            return event
        }
        dragMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged]) { [weak self] event in
            if let self, self.handleMouseDragged(event) { return nil }
            return event
        }
        mouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] event in
            if let self, !self.dragState.didStart { self.resetDragState() }
            return event
        }
    }

    private func removeMonitors() {
        if let m = mouseMonitor {
            NSEvent.removeMonitor(m)
            mouseMonitor = nil
        }
        if let m = dragMonitor {
            NSEvent.removeMonitor(m)
            dragMonitor = nil
        }
        if let m = mouseUpMonitor {
            NSEvent.removeMonitor(m)
            mouseUpMonitor = nil
        }
    }

    // MARK: - Mouse Down
    private func handleMouseDown(_ event: NSEvent) {
        guard canStartPanelDrag else { return }
        guard hasWindowContext(for: event) else { return }
        guard event.type == .leftMouseDown,
            !event.modifierFlags.contains(.control)
        else { return }
        let locWindow = event.locationInWindow
        let loc = convert(locWindow, from: nil)
        guard bounds.contains(loc) else { return }
        guard let panelSide else { return }
        let modifiers = ClickModifiers.from(event.modifierFlags)
        dragState.startPoint = locWindow
        dragState.didStart = false
        dragState.isResize = isResizeCursor
        if let appState {
            // Finder-style: resolve file under cursor, not stale selection
            let panelFrame = panelFrameInWindowCoordinates()
            if let gridFrames {
                // SwiftUI cell anchors use a top-left origin; NSView mouse points use the bottom-left origin.
                let gridPoint = CGPoint(x: loc.x, y: bounds.height - loc.y)
                let hitFile = displayedRows.first { file in
                    gridFrames[file.id]?.contains(gridPoint) == true
                }
                cachedSelection = hitFile.map {
                    DragSelectionResolver.resolveForHitFile($0, from: appState, side: panelSide)
                } ?? []
                if let hitFile {
                    // A thumbnail click selects through this monitor instead of a native row.
                    // Release an unrelated field editor so panel shortcuts reach the keyboard handler.
                    if !appState.inlineRename.isActive, window?.firstResponder is NSTextView {
                        window?.makeFirstResponder(nil)
                    }
                    onMouseDownFile?(hitFile, modifiers)
                }
            } else {
                cachedSelection = DragSelectionResolver.resolveForDrag(
                    from: appState,
                    side: panelSide,
                    windowPoint: locWindow,
                    panelFrame: panelFrame,
                    scrollView: fileScrollView,
                    rows: displayedRows
                )
                if let hitFile = DragSelectionResolver.fileUnderCursor(
                    windowPoint: locWindow,
                    scrollView: fileScrollView,
                    rows: displayedRows
                ) {
                    onMouseDownFile?(hitFile, modifiers)
                }
            }
        } else {
            cachedSelection = []
        }
    }

    // MARK: - Mouse Dragged
    private func handleMouseDragged(_ event: NSEvent) -> Bool {
        guard canStartPanelDrag else {
            resetDragState()
            return false
        }
        guard hasWindowContext(for: event) else { return false }
        guard shouldHandlePrimaryDrag(event) else { return false }
        guard !dragState.didStart, !dragState.isResize else { return false }
        guard let mouseDownPoint = dragState.startPoint else { return false }
        guard hasDragDependencies() else { return false }
        let currentWindowPoint = event.locationInWindow
        let currentPoint = convert(currentWindowPoint, from: nil)
        guard expandedBounds(tolerance: DragNSViewUI.dragStartTolerance).contains(currentPoint) else { return false }
        guard passedDragThreshold(from: mouseDownPoint, to: currentWindowPoint) else { return false }
        guard !cachedSelection.isEmpty else { return false }
        beginDrag(with: cachedSelection, urls: cachedSelection.map(\.urlValue), event: event)
        return true
    }

    // MARK: - Begin Drag
    func beginDrag(with files: [CustomFile], urls: [URL], event: NSEvent) {
        let mouseInView = convert(event.locationInWindow, from: nil)
        guard let promisedWriters = makeRemoteDragPromises(files: files, urls: urls) else { return }
        let draggingItems = DragSessionBuilder.makeDraggingItems(from: urls, at: mouseInView, promisedWriters: promisedWriters)
        guard !draggingItems.isEmpty else { return }
        dragState.didStart = true
        registerDragStart(files: files)
        log.debug("[DragNSView] starting drag with \(files.count) file(s) at \(mouseInView)")
        let session = beginDraggingSession(with: draggingItems, event: event, source: self)
        configureDraggingSession(session)
    }

    private func hasWindowContext(for event: NSEvent) -> Bool {
        guard let window = self.window else { return false }
        return event.window === window
    }

    private func hasDragDependencies() -> Bool {
        panelSide != nil && appState != nil
    }

    private var canStartPanelDrag: Bool {
        CntMenuCoord.shared.activeDialog == nil
            && dragDropManager?.showConfirmationDialog != true
            && window?.attachedSheet == nil
            && NSApp.modalWindow == nil
    }

    private func registerDragStart(files: [CustomFile]) {
        guard let panelSide, let appState else { return }
        dragDropManager?.startDrag(files: files, from: panelSide, appState: appState)
    }

    var dragContainsAppManagedNetworkMount: Bool {
        cachedSelection.contains { AppState.isAppManagedNetworkMountPath($0.urlValue) }
    }

    var isVirtualDrag: Bool {
        let archive = panelSide.map { appState?.archiveState(for: $0).isInsideArchive ?? false } ?? false
        return archive || cachedSelection.contains { AppState.isRemotePath($0.urlValue) }
    }

    func resolveDropContext(
        screenPoint: NSPoint,
        window: NSWindow,
        appState: AppState,
        dragDropManager: DragDropManager
    ) -> (side: FavPanelSide, target: URL?, isToParent: Bool) {
        let dragContext = makeDragLocationContext(screenPoint: screenPoint, window: window)
        let dropSide = dragDropManager.panelSide(atWindowX: dragContext.windowPoint.x)
        let panelFrame = panelFrameInWindowCoordinates()
        let parentDestination = resolveToParentDestination(
            windowPoint: window.convertPoint(fromScreen: dragContext.cursorScreenPoint),
            panelSide: dropSide,
            appState: appState,
            panelFrame: panelFrame
        )
        let dirUnderCursor = dragDropManager.resolveDirectoryUnderCursor(
            windowPoint: dragContext.windowPoint,
            panelSide: dropSide,
            appState: appState,
            panelFrame: panelFrame
        )
        let target = DragDropTargetResolver.preferredExplicitTarget(
            parent: parentDestination,
            directory: dirUnderCursor
        )
        return (dropSide, target, parentDestination != nil)
    }

    private func resolveDropDestination(side: FavPanelSide, targetURL: URL?, appState: AppState) -> URL {
        guard let targetURL else { return appState.url(for: side) }
        return appState.remoteURL(for: targetURL.path, on: side) ?? targetURL
    }

    func resolveToParentDestination(
        windowPoint: NSPoint,
        panelSide: FavPanelSide,
        appState: AppState,
        panelFrame: NSRect
    ) -> URL? {
        guard panelSide == self.panelSide else { return nil }
        let mode = appState.tabManager(for: panelSide).activeViewMode
        let trailingWidth = ParentNavigationStripPanel.trailingWidth(
            showsSortMenu: mode == .thumbnail || !TableHeaderStyle.showsColumnHeaders
        )
        let stripFrame = NSRect(
            x: panelFrame.minX,
            y: panelFrame.maxY - ParentEntryStripView.rowHeight,
            width: max(0, panelFrame.width - trailingWidth),
            height: ParentEntryStripView.rowHeight
        )
        guard stripFrame.contains(windowPoint) else { return nil }
        let state = appState.archiveState(for: panelSide)
        let currentURL = appState.url(for: panelSide)
        let archiveURLAtRoot = state.isInsideArchive && state.isAtArchiveRoot(currentPath: currentURL.path)
            ? state.archiveURL
            : nil
        return DragDropTargetResolver.parentDestination(
            currentURL: currentURL,
            archiveURLAtRoot: archiveURLAtRoot
        )
    }

    func updateToParentContact(_ contact: Bool, session: NSDraggingSession) {
        guard isToParentContact != contact, let firstFile = cachedSelection.first else { return }
        isToParentContact = contact
        let preview = DragSessionBuilder.makePreviewImage(
            firstURL: firstFile.urlValue,
            itemCount: cachedSelection.count,
            isContact: contact
        )
        session.enumerateDraggingItems(
            options: [],
            for: nil,
            classes: [NSURL.self],
            searchOptions: [:]
        ) { item, index, _ in
            guard index == 0 else { return }
            item.setDraggingFrame(item.draggingFrame, contents: preview)
        }
        log.debug("[ToParent] contact=\(contact)")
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
            screenPoint: screenPoint,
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

    func makeDragLocationContext(screenPoint: NSPoint, window: NSWindow) -> DragLocationContext {
        let cursorScreenPoint = currentMouseScreenPoint(fallback: screenPoint)
        let probeScreenPoint = dropTargetProbeScreenPoint(from: cursorScreenPoint)
        let windowPoint = window.convertPoint(fromScreen: probeScreenPoint)
        return DragLocationContext(
            cursorScreenPoint: cursorScreenPoint,
            probeScreenPoint: probeScreenPoint,
            windowPoint: windowPoint
        )
    }

    private func dragMoveTargetName(_ targetURL: URL?) -> String {
        targetURL?.lastPathComponent ?? "nil"
    }

    func logDragMove(
        hoverSide: FavPanelSide,
        targetURL: URL?
    ) {
        let targetPath = targetURL?.standardizedFileURL.path
        guard lastLoggedHoverSide != hoverSide || lastLoggedTargetPath != targetPath else { return }
        lastLoggedHoverSide = hoverSide
        lastLoggedTargetPath = targetPath
        log.debug("[DragNSView] hover panel=\(hoverSide) target=\(dragMoveTargetName(targetURL))")
    }

    func resetDragState() {
        dragState = DragState(startPoint: nil, didStart: false, isResize: false)
        cachedSelection = []
        isToParentContact = false
        lastLoggedHoverSide = nil
        lastLoggedTargetPath = nil
    }

}
