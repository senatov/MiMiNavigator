//
//  AppState+DetectionRefresh.swift
//  MiMiNavigator
//
//  Created by Iakov Senatov on 24.03.2026.
//  Copyright © 2026 Senatov. All rights reserved.
//

import FileModelKit
import Foundation

// MARK: - Remote Path Detection & Refresh
extension AppState {

    nonisolated static func isRemotePath(_ url: URL) -> Bool {
        // Check direct scheme first (clean case)
        if PathUtils.isRemoteURL(url) { return true }
        // Catch mangled URLs like file:///...Container/Data/ftp://host
        // that happen when remote URL got wrapped in fileURLWithPath()
        let raw = url.absoluteString
        let markers = ["ftp://", "sftp://", "/ftp:", "/sftp:", "webdavs://", "/webdavs:"]
        return markers.contains { raw.contains($0) }
    }

    func isRemotePanel(_ panel: FavPanelSide) -> Bool {
        Self.isRemotePath(url(for: panel))
    }

    private func normalizedRemotePath(for panelURL: URL) -> String {
        let path = panelURL.path
        return path.isEmpty ? "/" : path
    }

    private func beginRemoteRefresh(for panel: FavPanelSide) -> Bool {
        if remoteRefreshInFlightPanels.contains(panel) {
            remoteRefreshPendingPanels.insert(panel)
            log.debug("[AppState] refreshRemoteFiles queued for panel=\(panel)")
            return false
        }
        remoteRefreshInFlightPanels.insert(panel)
        return true
    }

    private func endRemoteRefresh(for panel: FavPanelSide) {
        remoteRefreshInFlightPanels.remove(panel)
        if remoteRefreshPendingPanels.remove(panel) != nil {
            Task { await refreshRemoteFiles(for: panel) }
        }
    }

    private func resetRemotePanelState(_ panel: FavPanelSide) {
        clearDisplayedFilesForRemoteRefresh(panel)
        setSelectedFile(nil, for: panel)
    }

    private func restoreRemoteSelection(from files: [CustomFile], on panel: FavPanelSide) {
        if let currentSelection = self[panel: panel].selectedFile,
            files.contains(where: { $0.id == currentSelection.id })
        {
            setSelectedFile(currentSelection, for: panel)
            return
        }
        setSelectedFile(firstRealFile(in: files), for: panel)
    }

    func refreshDetectedFiles(for panel: FavPanelSide, force: Bool = false) async {
        if isRemotePanel(panel) {
            log.debug("[AppState] refreshDetectedFiles routing to remote panel=\(panel)")
            await refreshRemoteFiles(for: panel)
            return
        }
        log.debug("[AppState] refreshDetectedFiles routing to local scanner panel=\(panel) force=\(force)")
        await scanner.refreshFiles(currSide: panel, force: force)
    }

    private func clearDisplayedFilesForRemoteRefresh(_ panel: FavPanelSide) {
        if panel == .left {
            displayedLeftFiles = []
        } else {
            displayedRightFiles = []
        }
    }

    private func applyRemoteFiles(_ files: [CustomFile], to panel: FavPanelSide) {
        if panel == .left {
            displayedLeftFiles = files
        } else {
            displayedRightFiles = files
        }
    }

    func refreshRemoteFiles(for panel: FavPanelSide) async {
        let panelURL = url(for: panel)
        guard Self.isRemotePath(panelURL) else {
            log.warning("[AppState] refreshRemoteFiles called for local panel=\(panel) url=\(panelURL.absoluteString)")
            return
        }
        let manager = RemoteConnectionManager.shared
        guard let connection = manager.connection(for: panelURL) else {
            log.error("[AppState] refreshRemoteFiles — no active connection")
            await recoverDisconnectedPanel(panel, target: panelURL)
            return
        }
        guard beginRemoteRefresh(for: panel) else { return }
        defer { endRemoteRefresh(for: panel) }
        do {
            // Use panel URL path — NOT conn.currentPath which may lag behind navigation.
            let remotePath = normalizedRemotePath(for: panelURL)
            log.info("[AppState] refreshRemoteFiles panel=\(panel) path=\(remotePath)")
            let items = try await manager.listDirectory(remotePath, on: connection)
            guard url(for: panel) == panelURL else {
                log.debug("[AppState] stale remote refresh skipped panel=\(panel) path=\(remotePath)")
                return
            }
            let allFiles = items.map { CustomFile(remoteItem: $0) }
            let showHidden = UserPreferences.shared.snapshot.showHiddenFiles
            let files: [CustomFile]
            if showHidden {
                files = allFiles
            } else {
                files = allFiles.filter { !$0.nameStr.hasPrefix(".") }
            }
            log.debug("[AppState] remote hidden filter: showHidden=\(showHidden) raw=\(allFiles.count) visible=\(files.count)")
            let sorted = applySorting(files)
            self[panel: panel].listingFailure = nil
            applyRemoteFiles(sorted, to: panel)
            restoreRemoteSelection(from: sorted, on: panel)
            log.info("[AppState] refreshRemoteFiles done panel=\(panel) path=\(remotePath) items=\(sorted.count)")
        } catch {
            guard url(for: panel) == panelURL else { return }
            log.error("[AppState] remote listing failed panel=\(panel): \(error.localizedDescription)")
            if await handleRemoteFailure(error, target: panelURL, panel: panel, connection: connection) { return }
            resetRemotePanelState(panel)
        }
    }
}
