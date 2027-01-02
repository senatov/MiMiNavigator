// AppState+Navigation.swift
// MiMiNavigator
//
// Created by Iakov Senatov on 11.03.2026.
// Copyright © 2025-2026 Senatov. All rights reserved.
// Description: Directory navigation with retry + spinner for slow volumes, parent nav.
//              Uses setScannerDirectoryAndRefresh to avoid left/right branching.

import AppKit
import FileModelKit
import Foundation

// MARK: - Directory Navigation
extension AppState {

    /// Navigate into a directory with retry logic and spinner for slow volumes (USB, NAS).
    /// Shows cached content instantly if available, then refreshes in background.
    func navigateToDirectory(_ newPath: String, on panel: FavPanelSide, displayPath: String? = nil) async {
        let finishMeasurement = AIWorkload.begin("Navigation")
        defer { finishMeasurement() }
        let navigationID = UUID()
        directoryNavigationIDs[panel] = navigationID
        let previousPath = path(for: panel)
        log.info("[Navigate] \(panel): '\(previousPath)' → '\(newPath)'")
        let tabManager = tabManager(for: panel)
        let activeTabID = tabManager.activeTabID
        let retainTabMode = isNavigatingFromHistory || (
            !tabManager.activeTabNeedsDirectoryMode && PathUtils.areEqual(Self.pathString(for: tabManager.activeTab.url), newPath)
        )
        if previousPath != newPath && !isNavigatingFromHistory,
           PathUtils.areEqual(Self.pathString(for: tabManager.activeTab.url), previousPath) {
            captureHistoryState(for: panel)
        }
        // --- Remote navigation handling ---
        if let remoteURL = URL(string: newPath), Self.isRemotePath(remoteURL) {
            log.info("[Navigate] remote: \(remoteURL)")
            await navigateToRemoteDirectory(remoteURL, on: panel, previousPath: previousPath)
            return
        }
        if remoteNavigationTargets.removeValue(forKey: panel) != nil {
            navigatingPanel = nil
            setLoading(panel, false)
            AutoFitScheduler.shared.setLoading(false, panel: panel, appState: self)
        }
        // --- End remote navigation handling ---

        await synchronizeArchiveState(for: newPath, on: panel)
        guard directoryNavigationIDs[panel] == navigationID, tabManager.activeTabID == activeTabID else { return }
        if PathUtils.areEqual(previousPath, newPath), !displayedFiles(for: panel).isEmpty {
            log.info("[Navigate] \(panel): skip redundant local navigation to '\(newPath)'")
            return
        }

        let showHidden = UserPreferences.shared.snapshot.showHiddenFiles
        let isArchive = archiveState(for: panel).isInsideArchive
        let usesPersistentCache = !isArchive && RecentDirectoryCache.supports(newPath)
        let cache = RecentDirectoryCache.shared
        async let diskFiles = usesPersistentCache ? cache.listing(at: newPath, showHidden: showHidden) : nil
        async let savedMode = usesPersistentCache && !retainTabMode ? cache.viewMode(at: newPath) : nil
        let memoryFiles = usesPersistentCache ? nil : await DirectoryContentCache.shared.lookup(newPath, showHidden: showHidden)?.files
        let (storedFiles, mode) = await (diskFiles, savedMode)
        let files = storedFiles ?? memoryFiles
        if previousPath.hasPrefix("/") {
            await DirectorySizeService.shared.cancelRequests(under: URL(fileURLWithPath: previousPath))
        }
        guard directoryNavigationIDs[panel] == navigationID, tabManager.activeTabID == activeTabID else { return }

        rememberCurrentSelection(for: panel)
        updateKnownDirectoryPath(URL(fileURLWithPath: newPath), for: panel, displayPath: displayPath)
        if let mode { tabManager.setActiveViewMode(mode, rememberForDirectory: false) }
        if !isNavigatingFromHistory { restoreThumbnailSorting(at: url(for: panel), on: panel) }
        setSelectedFile(nil, for: panel)
        multiSelectionManager?.resetAnchor(for: panel)

        if Self.isMountedVolumeRootPath(newPath) {
            log.info("[Navigate] \(panel): mounted volume root → background refresh")

            if let files { showCachedDirectory(files, at: newPath, on: panel) }

            let spinnerTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(200))
                if !Task.isCancelled, directoryNavigationIDs[panel] == navigationID { navigatingPanel = panel }
            }

            Task { [weak self] in
                guard let self else { return }
                defer {
                    spinnerTask.cancel()
                    if self.directoryNavigationIDs[panel] == navigationID, self.navigatingPanel == panel {
                        self.navigatingPanel = nil
                    }
                }

                guard self.directoryNavigationIDs[panel] == navigationID else { return }
                await self.scanner.clearCooldown(for: panel)
                guard self.directoryNavigationIDs[panel] == navigationID else { return }
                await self.setScannerDirectoryAndRefresh(newPath, for: panel, force: true)
                guard self.directoryNavigationIDs[panel] == navigationID, PathUtils.areEqual(self.path(for: panel), newPath) else { return }
                let files = self.displayedFiles(for: panel)
                if !files.isEmpty || Self.isReadableDirectory(newPath) {
                    log.info("[Navigate] \(panel): mounted volume refresh completed, \(files.count) files")
                    await DirectoryContentCache.shared.store(
                        path: newPath, files: files, showHidden: UserPreferences.shared.snapshot.showHiddenFiles)
                }
            }

            return
        }

        if let files {
            if navigatingPanel == panel { navigatingPanel = nil }
            setLoading(panel, false)
            AutoFitScheduler.shared.setLoading(false, panel: panel, appState: self)
            if usesPersistentCache { tabManager.rememberActiveDirectoryMode() }
            showCachedDirectory(files, at: newPath, on: panel)
            Task { [weak self] in
                guard let self, self.directoryNavigationIDs[panel] == navigationID else { return }
                await self.scanner.clearCooldown(for: panel)
                guard self.directoryNavigationIDs[panel] == navigationID else { return }
                await self.setScannerDirectoryAndRefresh(newPath, for: panel, force: true)
            }
            return
        }

        // --- Cache miss: scan with spinner + retry ---
        beginPanelNavigationLoading(for: panel)
        defer {
            if directoryNavigationIDs[panel] == navigationID {
                navigatingPanel = nil
                setLoading(panel, false)
                AutoFitScheduler.shared.setLoading(false, panel: panel, appState: self)
            }
        }
        let maxAttempts = 3
        for attempt in 1...maxAttempts {
            await scanner.clearCooldown(for: panel)
            guard directoryNavigationIDs[panel] == navigationID else { return }
            // Navigation is an explicit user action: it must scan even during a
            // batch mutation, otherwise the panel stays empty until manual refresh.
            await setScannerDirectoryAndRefresh(newPath, for: panel, force: true)
            guard directoryNavigationIDs[panel] == navigationID else { return }
            let files = displayedFiles(for: panel)
            if !files.isEmpty && PathUtils.areEqual(path(for: panel), newPath) {
                log.info("[Navigate] \(panel): SUCCESS on attempt \(attempt), \(files.count) files")
                await DirectoryContentCache.shared.store(path: newPath, files: files, showHidden: showHidden)
                restoreRememberedSelection(in: newPath, on: panel)
                if usesPersistentCache { tabManager.rememberActiveDirectoryMode() }
                return
            }
            if PathUtils.areEqual(path(for: panel), newPath),
                Self.isReadableDirectory(newPath)
            {
                log.info("[Navigate] \(panel): empty but readable dir accepted (attempt \(attempt))")
                await DirectoryContentCache.shared.store(path: newPath, files: files, showHidden: showHidden)
                restoreRememberedSelection(in: newPath, on: panel)
                if usesPersistentCache { tabManager.rememberActiveDirectoryMode() }
                return
            }
            if PathUtils.areEqual(path(for: panel), newPath),
                Self.isExistingDirectory(newPath),
                !Self.isReadableDirectory(newPath)
            {
                log.warning("[Navigate] \(panel): directory exists but is not readable, stopping retry: '\(newPath)'")
                break
            }
            if attempt < maxAttempts {
                log.warning("[Navigate] \(panel): attempt \(attempt) got 0 files, retrying in 1s...")
                try? await Task.sleep(for: .seconds(1))
                if directoryNavigationIDs[panel] != navigationID || !PathUtils.areEqual(path(for: panel), newPath) {
                    log.info("[Navigate] \(panel): path changed externally, aborting retry")
                    return
                }
            }
        }
        if displayedFiles(for: panel).isEmpty || !PathUtils.areEqual(path(for: panel), newPath) {
            log.error("\(#function) \(panel): nav failed after \(maxAttempts) attempts → back to '\(previousPath)'")
            await synchronizeArchiveState(for: previousPath, on: panel)
            updateKnownDirectoryPath(URL(fileURLWithPath: previousPath), for: panel)
            await setScannerDirectoryAndRefresh(previousPath, for: panel, force: true)
            if Self.isUserNavigablePath(newPath) {
                Self.showNavFailAlert(path: newPath, panel: panel)
            }
        }
    }

    // MARK: - Publish cached rows using the current panel sort
    func showCachedDirectory(_ files: [CustomFile], at path: String, on panel: FavPanelSide) {
        let sorted = applySorting(files)
        if panel == .left { displayedLeftFiles = sorted } else { displayedRightFiles = sorted }
        setSelectedFile(firstRealFile(in: sorted), for: panel)
        restoreRememberedSelection(in: path, on: panel)
        log.info("[Navigate] \(panel): displayed \(sorted.count) cached rows for '\(path)'")
    }

    // MARK: - Remote directory navigation (extracted for clean code)
    private func navigateToRemoteDirectory(_ remoteURL: URL, on panel: FavPanelSide, previousPath: String) async {
        log.info("[Navigate] \(panel): remote: \(remoteURL.absoluteString)")
        let manager = RemoteConnectionManager.shared
        guard let conn = manager.connection(for: remoteURL) else {
            await recoverDisconnectedPanel(panel, target: remoteURL)
            return
        }
        let target = remoteURL.absoluteString
        guard remoteNavigationTargets[panel] != target else {
            log.debug("[Navigate] \(panel): remote navigation already in progress")
            return
        }
        remoteNavigationTargets[panel] = target
        let previousFiles = panel == .left ? displayedLeftFiles : displayedRightFiles
        let previousSelection = self[panel: panel].selectedFile
        beginPanelNavigationLoading(for: panel)
        defer {
            if remoteNavigationTargets[panel] == target {
                remoteNavigationTargets[panel] = nil
                navigatingPanel = nil
                setLoading(panel, false)
                AutoFitScheduler.shared.setLoading(false, panel: panel, appState: self)
            }
        }
        let remotePath = remoteURL.path.isEmpty ? "/" : remoteURL.path
        do {
            let items = try await manager.listDirectory(remotePath, on: conn)
            guard remoteNavigationTargets[panel] == target else { return }
            let allFiles = items.map { CustomFile(remoteItem: $0) }
            let showHidden = UserPreferences.shared.snapshot.showHiddenFiles
            let files = showHidden ? allFiles : allFiles.filter { !$0.nameStr.hasPrefix(".") }
            let sorted = applySorting(files)
            await synchronizeArchiveState(for: target, on: panel)
            self[panel: panel].listingFailure = nil
            updatePath(remoteURL, for: panel)
            NetworkVisit.record(remoteURL)
            if panel == .left { displayedLeftFiles = sorted } else { displayedRightFiles = sorted }
            setSelectedFile(firstRealFile(in: sorted), for: panel)
            log.info("[Navigate] \(panel): remote SUCCESS, \(sorted.count) files")
        } catch {
            guard remoteNavigationTargets[panel] == target else { return }
            log.error("[Navigate] \(panel): remote FAILED '\(remotePath)' error=\(error.localizedDescription)")
            if await handleRemoteFailure(error, target: remoteURL, panel: panel, connection: conn) { return }
            if path(for: panel) == previousPath {
                if panel == .left { displayedLeftFiles = previousFiles } else { displayedRightFiles = previousFiles }
                setSelectedFile(previousSelection, for: panel)
            }
        }
    }

    /// Handle ".." (parent directory) navigation — archive-aware
    func navigateToParent(on panel: FavPanelSide) async {
        let state = archiveState(for: panel)
        let currentURL = url(for: panel)
        let currentPath = currentURL.path
        if Self.isRemotePath(currentURL) {
            await navigateToParentRemote(on: panel)
            return
        }
        if state.isInsideArchive && state.isAtArchiveRoot(currentPath: currentPath) {
            await exitArchive(on: panel)
            return
        }
        let parentURL = currentURL.deletingLastPathComponent()
        guard parentURL.path != currentPath else {
            log.debug("[Navigate] \(panel): already at filesystem root")
            return
        }
        await navigateToDirectory(parentURL.path, on: panel)
        selectFileByURL(currentURL.standardizedFileURL, on: panel)
    }

    // MARK: - Navigate to Remote Parent
    private func navigateToParentRemote(on panel: FavPanelSide) async {
        let currentURL = url(for: panel)
        let parentPath = (currentURL.path as NSString).deletingLastPathComponent
        guard let target = Self.remoteURL(for: parentPath, relativeTo: currentURL) else { return }
        await navigateToDirectory(target.absoluteString, on: panel)
    }

    // MARK: - Navigation History
    func navigationHistory(for panel: FavPanelSide) -> PanelNavigationHistory {
        panel == .left ? leftNavigationHistory : rightNavigationHistory
    }

    func recordNavigation(to path: String, panel: FavPanelSide) {
        guard !isNavigatingFromHistory else { return }
        let url = URL(fileURLWithPath: path).standardizedFileURL
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            navigationHistory(for: panel).navigateTo(url)
            let retainedPaths = leftNavigationHistory.recentContextPaths() + rightNavigationHistory.recentContextPaths()
            directorySizeRevisions.prune(keeping: retainedPaths)
            Task { await DirectorySizeService.shared.pruneCache(keeping: retainedPaths) }
        }
    }

    // MARK: - Nav fail helpers

    /// paths worth alerting on — real user dirs, not numeric/tmp/system junk
    nonisolated static func isUserNavigablePath(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        // skip pure-numeric last component (stale index saved as path)
        let last = (path as NSString).lastPathComponent
        if last.allSatisfy({ $0.isNumber }) { return false }
        // skip known system noise dirs
        let systemPrefixes = ["/tmp", "/var/folders", "/private/var", "/dev", "/proc"]
        if systemPrefixes.contains(where: { path.hasPrefix($0) }) { return false }
        return true
    }

    @MainActor
    private static func showNavFailAlert(path: String, panel: FavPanelSide) {
        log.warning("\(#function) panel=\(panel) path='\(path)'")
        ErrorAlertService.show(
            title: "Can't Open Folder",
            message:
                "Couldn't read contents of:\n\(path)\n\nPossible causes: no access permission, drive disconnected, or path no longer exists.",
            style: .warning
        )
    }

    nonisolated static func isMountedVolumeRootPath(_ path: String) -> Bool {
        let normalized = NSString(string: path).standardizingPath
        guard normalized.hasPrefix("/Volumes/"), normalized != "/Volumes" else { return false }
        return normalized.split(separator: "/").count == 2
    }

    /// Extracts "scheme://user@host[:port]" from a full mountPath URL string.
    /// e.g. "sftp://demo@test.rebex.net/pub/docs" → "sftp://demo@test.rebex.net"
    nonisolated static func remoteOrigin(from mountPath: String) -> String {
        guard let url = URL(string: mountPath),
            let scheme = url.scheme,
            let host = url.host
        else { return mountPath }
        let userPart = url.user.map { "\($0)@" } ?? ""
        let portPart: String
        if let port = url.port,
            !((scheme == "sftp" && port == 22) || (scheme == "ftp" && port == 21))
        {
            portPart = ":\(port)"
        } else {
            portPart = ""
        }
        return "\(scheme)://\(userPart)\(host)\(portPart)"
    }

    // MARK: - Existing Directory Check
    nonisolated static func isExistingDirectory(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    /// True when path exists as a directory AND FileManager can open it (even if empty).
    nonisolated static func isReadableDirectory(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir),
            isDir.boolValue
        else { return false }
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: path)
            return true
        } catch {
            return false
        }
    }
}
