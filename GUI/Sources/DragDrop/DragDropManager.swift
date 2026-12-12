// DragDropManager.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 22.01.2026.
// Copyright © 2026 Senatov. All rights reserved.

import FileModelKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - DragDropManager
/// Central coordinator for drag-and-drop between panels and external apps.
/// Owns pending transfer state, confirmation dialog, and drag session tracking.
@MainActor
@Observable
final class DragDropManager {
    static let shared = DragDropManager()
    @ObservationIgnored weak var leftParentButton: NSView?
    @ObservationIgnored weak var rightParentButton: NSView?

    /// Currently pending transfer (shown in confirmation dialog)
    var pendingOperation: FileTransferOperation?

    /// Whether the confirmation dialog is visible
    var showConfirmationDialog: Bool = false

    /// Files being dragged in the current session (set by both SwiftUI .onDrag and AppKit NSDraggingSession)
    var draggedFiles: [CustomFile] = []

    /// Panel where the current internal drag started.
    var dragSourcePanelSide: FavPanelSide?

    private var dragCleanupTask: Task<Void, Never>?
    private weak var dragAppState: AppState?
    private var leftPanelWidth: CGFloat = 0
    private var panelsContainerWidth: CGFloat = 0

    /// Currently highlighted drop target folder
    var dropTargetPath: URL?

    /// Explicit destination supplied by a SwiftUI drop zone outside the file table.
    var dropDestinationOverride: URL?

    private func transferURLs(from files: [CustomFile]) -> [URL] {
        files.map(\.urlValue)
    }

    private func destinationIsRemote(_ destination: URL) -> Bool {
        AppState.isRemotePath(destination)
    }

    nonisolated static func isNoOpTransfer(sourceURLs: [URL], destination: URL) -> Bool {
        return !sourceURLs.isEmpty && sourceURLs.allSatisfy {
            let parent = $0.deletingLastPathComponent()
            if AppState.isRemotePath(parent) || AppState.isRemotePath(destination) {
                return AppState.remoteOrigin(from: parent.absoluteString) == AppState.remoteOrigin(from: destination.absoluteString)
                    && NSString(string: parent.path).standardizingPath == NSString(string: destination.path).standardizingPath
            }
            return parent.standardizedFileURL == destination.standardizedFileURL
        }
    }

    /// Register files being dragged. Called from SwiftUI .onDrag (grid mode) and DragNSView (list mode).
    func startDrag(files: [CustomFile], from panelSide: FavPanelSide, appState: AppState? = nil) {
        log.debug("[DnD] drag started: \(files.count) item(s) from \(panelSide)")
        if let appState, appState.focusedPanel != panelSide {
            appState.focusedPanel = panelSide
            log.debug("[DnD] focus → \(panelSide) at drag start")
        }
        draggedFiles = files
        dragSourcePanelSide = panelSide
        dragAppState = appState
        scheduleStaleDragCleanup()
    }

    func endDrag() {
        dragCleanupTask?.cancel()
        dragCleanupTask = nil
        draggedFiles = []
        dragSourcePanelSide = nil
        dragAppState = nil
        dropTargetPath = nil
        dropDestinationOverride = nil
    }

    private func scheduleStaleDragCleanup() {
        dragCleanupTask?.cancel()
        dragCleanupTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(30))
            guard !showConfirmationDialog, !draggedFiles.isEmpty else { return }
            log.debug("[DnD] stale drag cleanup: \(draggedFiles.count) item(s)")
            endDrag()
        }
    }

    // MARK: - Panel Geometry
    func updatePanelGeometry(leftPanelWidth: CGFloat, containerWidth: CGFloat) {
        guard leftPanelWidth > 0, containerWidth > 0 else { return }
        self.leftPanelWidth = leftPanelWidth
        panelsContainerWidth = containerWidth
    }

    func panelSide(atWindowX x: CGFloat) -> FavPanelSide {
        let fallbackDivider = panelsContainerWidth > 0 ? panelsContainerWidth / 2 : x
        let dividerX = leftPanelWidth > 0 ? min(leftPanelWidth, panelsContainerWidth) : fallbackDivider
        return x < dividerX ? .left : .right
    }

    func setDropTarget(_ url: URL?) {
        dropTargetPath = url
    }

    func setDropDestinationOverride(_ url: URL?) {
        dropDestinationOverride = url
    }

    // MARK: - Resolve Row Under Cursor
    /// Given a window Y coordinate and panel side, find the directory row under the cursor.
    /// Returns the directory URL if cursor is over a directory row, otherwise nil.
    func resolveDirectoryUnderCursor(
        windowPoint: NSPoint,
        panelSide: FavPanelSide,
        appState: AppState,
        panelFrame: NSRect
    ) -> URL? {
        let rowHeight = FilePanelStyle.rowHeight
        let yInPanel = panelFrame.maxY - windowPoint.y
        let rowY = yInPanel - TableHeaderStyle.visibleHeight - FileTableRowsView.topInset
        guard rowY >= 0 else { return nil }
        let rowIndex = Int(floor(rowY / rowHeight))
        let files = appState.displayedFiles(for: panelSide)
        guard rowIndex >= 0, rowIndex < files.count else { return nil }
        let file = files[rowIndex]
        guard !ParentDirectoryEntry.isParentEntry(file) else { return nil }
        guard file.isDirectory || file.isSymbolicDirectory else { return nil }
        return appState.remoteURL(for: file.pathStr, on: panelSide) ?? file.urlValue
    }

    // MARK: - Prepare Transfer
    /// Stage a transfer operation and show confirmation dialog.
    func prepareTransfer(
        files: [CustomFile],
        to destination: URL,
        from sourcePanelSide: FavPanelSide?
    ) {
        let resolvedDestination = resolveArchiveRootDestination(files: files, destination: destination)
        let sourceURLs = files.map { file in
            sourcePanelSide.flatMap { dragAppState?.remoteURL(for: file.pathStr, on: $0) } ?? file.urlValue
        }
        guard !Self.isNoOpTransfer(sourceURLs: sourceURLs, destination: resolvedDestination) else {
            log.debug("[DnD] ignored no-op drop into source directory: \(resolvedDestination.standardizedFileURL.path)")
            return
        }
        log.debug("[DnD] prepareTransfer: \(files.count) file(s) → \(destinationDisplayName(resolvedDestination))")
        InfoPopupController.hideAll(reason: "drag-drop-prepare", immediate: true)
        ProgressPanel.shared.hide()
        showConfirmationDialog = sourcePanelSide != nil || FileOperationConfirmation.isRequired(for: files.count)
        pendingOperation = makePendingOperation(
            files: files,
            destination: resolvedDestination,
            sourcePanelSide: sourcePanelSide
        )
    }

    // MARK: - Archive Root Destination
    private func resolveArchiveRootDestination(files: [CustomFile], destination: URL) -> URL {
        guard let appState = dragAppState else { return destination }
        let states = [appState.archiveState(for: .left), appState.archiveState(for: .right)]
        let resolved = ArchiveTransferDestinationResolver.resolve(
            files: files,
            destination: destination,
            archiveStates: states
        )
        if resolved.standardizedFileURL.path != destination.standardizedFileURL.path {
            log.info("[DnD] archive temp-root destination corrected: \(destination.path) → \(resolved.path)")
        }
        return resolved
    }

    private func makePendingOperation(
        files: [CustomFile],
        destination: URL,
        sourcePanelSide: FavPanelSide?
    ) -> FileTransferOperation {
        FileTransferOperation(
            sourceFiles: files,
            destinationPath: destination,
            sourcePanelSide: sourcePanelSide
        )
    }

    // MARK: - Execute Transfer
    func takePendingOperation() -> FileTransferOperation? {
        guard let operation = pendingOperation else { return nil }
        pendingOperation = nil
        showConfirmationDialog = false
        endDrag()
        return operation
    }

    // MARK: - Execute Transfer
    func executeTransfer(action: FileTransferAction, operation: FileTransferOperation, appState: AppState) async {
        await Task.yield()
        switch action {
            case .abort:
                log.debug("[DnD] transfer aborted")
            case .move:
                await performFileOp(.move, operation: operation, appState: appState)
            case .copy:
                await performFileOp(.copy, operation: operation, appState: appState)
        }
    }

    // MARK: - Perform File Operation
    private func sourceFilesAreRemote(_ files: [CustomFile]) -> Bool {
        !files.isEmpty && files.allSatisfy { AppState.isRemotePath($0.urlValue) }
    }

    private func sourceFilesAreLocal(_ files: [CustomFile]) -> Bool {
        !files.isEmpty && files.allSatisfy { !AppState.isRemotePath($0.urlValue) }
    }

    private func hasMixedSourceLocality(_ files: [CustomFile]) -> Bool {
        !files.isEmpty && !sourceFilesAreRemote(files) && !sourceFilesAreLocal(files)
    }

    private func performFileOp(
        _ kind: FileTransferAction,
        operation: FileTransferOperation,
        appState: AppState
    ) async {
        let files = operation.sourceFiles
        let urls = transferURLs(from: files)
        let dest = operation.destinationPath
        let sourceIsRemote = sourceFilesAreRemote(files)
        let sourceIsLocal = sourceFilesAreLocal(files)
        let destIsRemote = destinationIsRemote(dest)

        if hasMixedSourceLocality(files) {
            log.error("[DnD] mixed local/remote drag set is not supported")
            return
        }

        if sourceIsRemote && !destIsRemote {
            await performRemoteDownload(kind, operation: operation, appState: appState)
            return
        }

        if sourceIsLocal && destIsRemote {
            await performRemoteUpload(kind, operation: operation, appState: appState)
            return
        }

        if sourceIsRemote && destIsRemote {
            await BatchOpsCoord.shared.performRemoteToRemoteTransfer(
                files: files,
                destination: dest,
                sourcePanel: operation.sourcePanelSide,
                appState: appState,
                moveSource: kind == .move
            )
            return
        }

        guard sourceIsLocal && !destIsRemote else {
            log.error("[DnD] invalid transfer routing state")
            return
        }

        log.info("[DnD] \(kind) \(urls.count) item(s) → \(dest.lastPathComponent)")
        do {
            let progress: FileOpProgress
            switch kind {
                case .move: progress = try await FileOpsEngine.shared.move(items: urls, to: dest)
                case .copy: progress = try await FileOpsEngine.shared.copy(items: urls, to: dest)
                case .abort: return
            }
            if kind == .move && progress.errors.isEmpty && !progress.isCancelled {
                var markedCount = 0
                for url in urls {
                    if await ArchiveManager.shared.markDirtyByTempPath(url.path) {
                        markedCount += 1
                    }
                }
                log.info("[DnD] archive dirty by moved source URL: \(markedCount)/\(urls.count)")
            }
            let outcome: FileOperationOutcomePresenter.Operation = kind == .move ? .move : .copy
            let transfers = progress.completedTransfers
            let refresh = { @MainActor () -> Void in
                Task { @MainActor in await self.refreshAffectedPanels(appState: appState, operation: operation) }
            }
            let undo = kind == .move
                ? FileOperationOutcomePresenter.moveUndo(from: transfers.map(\.destination), to: transfers.map(\.source), refresh: refresh)
                : FileOperationOutcomePresenter.copyUndo(progress: progress, sources: urls, refresh: refresh)
            if progress.isCancelled {
                FileOperationOutcomePresenter.cancelled(outcome)
            } else if progress.errors.isEmpty {
                FileOperationOutcomePresenter.success(outcome, itemCount: urls.count, resultURL: dest, undo: undo)
            } else {
                FileOperationOutcomePresenter.failure(outcome, message: progress.failureSummary, undo: undo)
            }
        } catch {
            log.error("[DnD] \(kind) failed: \(error.localizedDescription)")
            let outcome: FileOperationOutcomePresenter.Operation = kind == .move ? .move : .copy
            FileOperationOutcomePresenter.failure(outcome, error: error)
        }
        await refreshAffectedPanels(appState: appState, operation: operation)
    }

    private func panelPath(_ side: FavPanelSide, in appState: AppState) -> URL {
        switch side {
            case .left:
                return appState.leftURL
            case .right:
                return appState.rightURL
        }
    }

    // MARK: - Refresh Affected Panels
    /// Refresh only the panels whose directories overlap with source or destination.
    /// Uses Set to avoid double-refreshing the same panel.
    /// Remote panels are refreshed via refreshRemoteFiles, not local scanner.
    func refreshAffectedPanels(appState: AppState, operation: FileTransferOperation, refreshSource: Bool = true) async {
        if let sourceSide = operation.sourcePanelSide {
            appState.unmarkAll(on: sourceSide)
        }
        var refreshed = Set<FavPanelSide>()
        let destPath = operation.destinationPath.standardizedFileURL.path
        for side in [FavPanelSide.left, .right] {
            let panelURL = panelPath(side, in: appState)
            if AppState.isRemotePath(panelURL) {
                if AppState.isRemotePath(operation.destinationPath),
                   panelURL.path == operation.destinationPath.path {
                    refreshed.insert(side)
                }
                continue
            }

            let panelPath = panelURL.standardizedFileURL.path
            if pathsOverlap(panelPath, destPath) {
                refreshed.insert(side)
            }
        }
        if refreshSource, let sourceSide = operation.sourcePanelSide {
            refreshed.insert(sourceSide)
        }
        for side in refreshed {
            let panelURL = panelPath(side, in: appState)
            if AppState.isRemotePath(panelURL) {
                await appState.refreshRemoteFiles(for: side)
            } else {
                await appState.refreshFiles(for: side)
            }
        }
        log.debug("[DnD] refreshed panels: \(refreshed)")
    }

    private func pathsOverlap(_ firstPath: String, _ secondPath: String) -> Bool {
        isAncestorOrSame(firstPath, of: secondPath)
            || isAncestorOrSame(secondPath, of: firstPath)
    }

    private func isAncestorOrSame(_ ancestorPath: String, of descendantPath: String) -> Bool {
        if ancestorPath == descendantPath { return true }
        if ancestorPath == "/" { return descendantPath.hasPrefix("/") }
        return descendantPath.hasPrefix(ancestorPath + "/")
    }
}
