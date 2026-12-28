// CntMenuCoord+BackgroundActions.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 04.02.2026.
// Copyright © 2026 Senatov. All rights reserved.
// Description: Handles PanelBackgroundAction dispatching from panel empty area context menu

import AppKit
import FileModelKit
import Foundation

// MARK: - Panel Background Actions Handler
/// Extension handling PanelBackgroundAction dispatching
extension CntMenuCoord {

    /// Handles panel background context menu actions (right-click on empty area)
    func handlePanelBackgroundAction(_ action: PanelBackgroundAction, for panel: FavPanelSide, appState: AppState) {
        let currentPath = getDestinationPath(for: panel, appState: appState)
        log.debug("\(#function) action=\(action.rawValue) panel=\(panel) path='\(currentPath.path)'")
        switch action {
            case .goUp:
                navigateUp(from: currentPath, panel: panel, appState: appState)
            case .goBack:
                navigateHistoryBack(panel: panel, appState: appState)
            case .goForward:
                navigateHistoryForward(panel: panel, appState: appState)
            case .refresh:
                refreshPanel(panel, appState: appState)
            case .newFolder:
                performNewFolder(in: currentPath, appState: appState)
            case .newFile:
                performNewFile(in: currentPath, appState: appState)
            case .paste:
                performAsync { [weak self] in
                    guard let self = self else { return }
                    await self.performPaste(to: panel, appState: appState)
                }
            case .sortByName:
                sortPanelBackground(by: .name, panel: panel, appState: appState)
            case .sortByDate:
                sortPanelBackground(by: .date, panel: panel, appState: appState)
            case .sortBySize:
                sortPanelBackground(by: .size, panel: panel, appState: appState)
            case .sortByType:
                sortPanelBackground(by: .type, panel: panel, appState: appState)
            case .openInFinder:
                RevealInFinderService.shared.revealInFinder(currentPath)
            case .openInTerminal, .console:
                openTerminal(at: currentPath)
            case .mirrorPath:
                mirrorPathToOtherPanel(panel, appState: appState)
            case .openMarkedOnOtherPanel:
                openFirstMarkedDirectoryOnOtherPanel(panel, appState: appState)
            case .copyAsPathname:
                copyCurrentPathToPasteboard(currentPath)
        }
    }

    // MARK: - Sort Panel Background
    private func sortPanelBackground(by key: SortKeysEnum, panel: FavPanelSide, appState: AppState) {
        appState.focusedPanel = panel
        appState.updateSorting(key: key, ascending: true)
        if key == .size {
            Task { @MainActor in
                _ = await DirectorySizeService.shared.hydrateCachedSizes(for: appState.displayedLeftFiles)
                _ = await DirectorySizeService.shared.hydrateCachedSizes(for: appState.displayedRightFiles)
                appState.updateSorting()
            }
        }
    }

    func navigateUp(from currentPath: URL, panel: FavPanelSide, appState: AppState) {
        Task { @MainActor in
            await appState.navigateToParent(on: panel)
        }
    }

    func navigateHistoryBack(panel: FavPanelSide, appState: AppState) {
        appState.captureHistoryState(for: panel)
        guard let path = appState.selectionsHistory.goBack() else {
            log.debug("\(#function) no history panel=\(panel)")
            return
        }
        Task { @MainActor in
            await appState.navigateToHistory(path, on: panel)
        }
    }

    func navigateHistoryForward(panel: FavPanelSide, appState: AppState) {
        appState.captureHistoryState(for: panel)
        guard let path = appState.selectionsHistory.goForward() else {
            log.debug("\(#function) no history panel=\(panel)")
            return
        }
        Task { @MainActor in
            await appState.navigateToHistory(path, on: panel)
        }
    }

    // MARK: - Navigation

    /// Navigate panel to specified path (with retry + spinner for slow volumes)
    func navigateTo(_ url: URL, panel: FavPanelSide, appState: AppState) {
        log.debug("\(#function) url='\(AppState.pathString(for: url))' panel=\(panel)")
        Task { @MainActor in
            await appState.navigateToDirectory(AppState.pathString(for: url), on: panel)
        }
    }

    /// Refresh single panel
    func refreshPanel(_ panel: FavPanelSide, appState: AppState) {
        log.debug("\(#function) panel=\(panel)")
        Task { @MainActor in
            await appState.scanner.refreshFiles(currSide: panel)
        }
    }

    // MARK: - Create Operations

    /// Determine which panel contains the given directory path
    func panelForPath(_ path: String, appState: AppState) -> FavPanelSide {
        if PathUtils.areEqual(appState.leftPath, path) { return .left }
        if PathUtils.areEqual(appState.rightPath, path) { return .right }
        return appState.focusedPanel
    }

    /// Show Create Folder dialog so the user can enter a name
    func performNewFolder(in directory: URL, appState: AppState) {
        log.debug("\(#function) showing dialog for directory='\(directory.path)'")
        activeDialog = .createFolder(parentURL: directory)
    }

    /// Show Create File dialog so the user can enter a name
    func performNewFile(in directory: URL, appState: AppState) {
        log.debug("\(#function) showing dialog for directory='\(directory.path)'")
        activeDialog = .createFile(parentURL: directory)
    }

    /// Create new empty file in directory, then select it
    func performCreateFile(name: String, at directory: URL, appState: AppState) async {
        log.debug("\(#function) name='\(name)' at='\(directory.path)'")

        isProcessing = true
        defer { isProcessing = false }
        let newFileURL = childURL(name: name, parentURL: directory)
        do {
            if AppState.isRemotePath(directory) {
                let connection = try remoteConnection(for: directory)
                try await connection.provider.createFile(at: newFileURL.path)
            } else {
                guard directory.isFileURL else { throw CocoaError(.fileNoSuchFile) }
                try Data().write(to: newFileURL, options: .withoutOverwriting)
            }
            let createdName = newFileURL.lastPathComponent
            let panel = panelForURL(directory, appState: appState)
            await appState.refreshAndSelect(name: createdName, on: panel)
            let otherPanel: FavPanelSide = panel == .left ? .right : .left
            refreshPanel(otherPanel, appState: appState)
            activeDialog = nil
            log.info("\(#function) ok — '\(createdName)' created, selecting on \(panel)")
        } catch {
            logCreationError(operation: "Create file", targetURL: newFileURL, error: error)
            activeDialog = nil
            showCreationError(title: L10n.Error.failedToCreateFile, operation: "Create file", targetURL: newFileURL, error: error)
        }
    }

    // MARK: - Cross-Panel Operations

    /// Mirror current panel's path and visual configuration to the opposite panel.
    func mirrorPathToOtherPanel(_ panel: FavPanelSide, appState: AppState) {
        let currentPath = getDestinationPath(for: panel, appState: appState)
        let otherPanel: FavPanelSide = panel == .left ? .right : .left
        let sourceMode = appState.tabManager(for: panel).activeViewMode
        let sourceThumbSize = PanelViewModeStore.shared.thumbSize(for: panel)
        let sourceLayout = ColumnLayoutStore.shared.snapshot(for: panel)
        let sourceFilter = panel == .left ? appState.leftFilterQuery : appState.rightFilterQuery
        let sourceSelectionURL = appState.panel(panel).selectedFile?.urlValue
        log.info("[MirrorPanel] '\(currentPath.path)' \(panel) → \(otherPanel) mode=\(sourceMode.rawValue)")
        Task { @MainActor in
            appState.tabManager(for: otherPanel).setActiveViewMode(sourceMode)
            PanelViewModeStore.shared.setThumbSize(sourceThumbSize, for: otherPanel)
            ColumnLayoutStore.shared.apply(sourceLayout, to: otherPanel)
            if otherPanel == .left { appState.leftFilterQuery = sourceFilter } else { appState.rightFilterQuery = sourceFilter }
            await appState.navigateToDirectory(currentPath.path, on: otherPanel)
            ColumnLayoutStore.shared.apply(sourceLayout, to: otherPanel)
            AutoFitScheduler.shared.preserveMirroredLayout(panel: otherPanel, path: currentPath.path)
            if let sourceSelectionURL { appState.selectFileByURL(sourceSelectionURL, on: otherPanel) }
        }
    }

    /// Open the first marked directory on the opposite panel
    func openFirstMarkedDirectoryOnOtherPanel(_ panel: FavPanelSide, appState: AppState) {
        let markedDirs = appState.markedCustomFiles(for: panel).filter { $0.isDirectory }
        guard let firstDir = markedDirs.first else {
            log.warning("[OpenMarkedOnOther] no marked directories on \(panel)")
            return
        }

        let resolvedURL = firstDir.urlValue.resolvingSymlinksInPath()
        let targetPath = resolvedURL.path

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: targetPath, isDirectory: &isDir), isDir.boolValue else {
            log.warning("[OpenMarkedOnOther] not a valid directory: '\(targetPath)'")
            return
        }

        let otherPanel: FavPanelSide = panel == .left ? .right : .left
        log.info("[OpenMarkedOnOther] dir='\(firstDir.nameStr)' → panel=\(otherPanel)")
        navigateTo(resolvedURL, panel: otherPanel, appState: appState)
    }

    // MARK: - Clipboard (Background)

    /// Copy current directory path to pasteboard
    private func copyCurrentPathToPasteboard(_ url: URL) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(url.path, forType: .string)
        log.info("[Background] copied path to clipboard: '\(url.path)'")
    }


    // MARK: - Terminal

    func openTerminal(at url: URL) {
        let directory = url.path
        // An explicit command replaces the profile startup command for this window only.
        let source = """
            on run argv
                set targetPath to quoted form of (item 1 of argv)
                tell application "Terminal"
                    do script ("cd -- " & targetPath & " && clear")
                    activate
                end tell
            end run
            """
        Task.detached {
            do {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-e", source, directory]
                process.standardOutput = FileHandle.nullDevice
                let errors = Pipe()
                process.standardError = errors
                try process.run()
                let output = errors.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else {
                    throw NSError(domain: "Terminal", code: Int(process.terminationStatus), userInfo: [
                        NSLocalizedDescriptionKey: String(decoding: output, as: UTF8.self)
                    ])
                }
                log.info("[Terminal] opened directory='\(directory)'")
            } catch {
                log.error("[Terminal] open failed: \(error.localizedDescription)")
                await MainActor.run {
                    InAppNoticeCenter.shared.showError(title: "Open in Terminal Failed", message: error.localizedDescription)
                }
            }
        }
    }
}
